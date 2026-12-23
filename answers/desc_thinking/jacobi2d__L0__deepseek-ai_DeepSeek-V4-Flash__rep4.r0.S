    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Constants
    movsd   .Lscale, %xmm14              # 0.2
    vbroadcastsd .Lscale, %ymm14          # broadcast 0.2 to ymm

    # Prepare loop counts
    mov     %rsi, %r9                    # r9 = n
    sub     $2, %r9                      # r9 = n-2 (inner loop count)
    mov     %rsi, %r10
    sub     $1, %r10                     # r10 = n-1 (bound for i)
    mov     %rsi, %r11
    imul    %rsi, %r11                   # r11 = n*n

    # Offset calculations
    mov     %rsi, %rax
    shl     $3, %rax                     # rax = n * 8 (bytes per row)
    mov     %rax, %r15                   # r15 = row stride in bytes

    xor     %r12, %r12                   # r12 = t counter
.Ltloop:
    cmpq    %rdi, %r12
    jge     .Ldone

    # -------- First update: B from A --------
    xor     %r13, %r13                   # r13 = i counter (0-based, inner loop i from 1)
    lea     (%rsi,%rsi,1), %r14
    sub     $2, %r14                     # r14 = n + n - 2 = 2n - 2 (end condition for i)

.Li_loop1:
    lea     (%rsi,%r13,8), %rax          # rax = (i*n)*8 offset (for row i)
    lea     (%rax,%r15,1), %rbx          # rbx = offset (i+1)*n
    lea     (%rax,%r15,1), %r8
    mov     %r13, %rcx
    inc     %rcx
    imul    %rsi, %rcx
    lea     (%rcx,%r15,1), %r9           # r9 = offset (i+1)*n*8? — will recompute
    # Simpler: for each i, loop over j
    xor     %r14, %r14                   # use r14 as j counter (1-based)

    mov     %r13, %rax
    inc     %rax
    imul    %rsi, %rax
    lea     (%rax,%rsi,1), %rbx          # (i+1)*n offset

    mov     %r13, %rax
    dec     %rax
    imul    %rsi, %rax
    lea     (%rax,%rsi,1), %rcx          # (i-1)*n offset

    mov     %r13, %rax
    imul    %rsi, %rax
    lea     (%rax,%rsi,1), %r8           # i*n offset

    lea     (%r8,%r15,1), %r9            # (i+1)*n offset (bytes)

    xor     %r14, %r14
    lea     (%rsi,%r14,8), %rdi          # for j counter
    mov     %rsi, %r11
    sub     $2, %r11                     # loop count j=1..n-2

.Lj_loop1:
    # compute offset for B[i*n + j]
    mov     %r8, %rax
    add     %r14, %rax                   # offset = i*n + j
    lea     (%rdx,%rax,8), %r9           # address of A[i*n+j]
    lea     (%rcx,%rax,8), %r10          # address of B[i*n+j]

    # load A values
    vmovsd  (%r9), %xmm0                 # A[i*n+j]
    vmovsd  -8(%r9), %xmm1               # A[i*n+j-1]
    vmovsd  8(%r9), %xmm2                # A[i*n+j+1]
    vmovsd  (%r9,%r15,1), %xmm3          # A[(i+1)*n+j]
    vmovsd  (%r9,%r15,-1), %xmm4         # A[(i-1)*n+j] — wrong: use different
    # correct: A[(i-1)*n+j] = A[i*n+j - n]
    mov     %r8, %rax
    sub     %rsi, %rax                   # (i-1)*n
    lea     (%rdx,%rax,8), %r11          # address A[(i-1)*n+0]
    mov     %r14, %rbx
    imul    $8, %rbx
    add     %rbx, %r11
    vmovsd  (%r11), %xmm4                # A[(i-1)*n+j]

    vaddsd  %xmm1, %xmm0, %xmm0          # xmm0 = A[i*n+j] + A[i*n+j-1]
    vaddsd  %xmm2, %xmm0, %xmm0          # + A[i*n+j+1]
    vaddsd  %xmm3, %xmm0, %xmm0          # + A[(i+1)*n+j]
    vaddsd  %xmm4, %xmm0, %xmm0          # + A[(i-1)*n+j]
    vmulsd  %xmm14, %xmm0, %xmm0         # * 0.2

    vmovsd  %xmm0, (%r10)                # B[i*n+j] = result

    inc     %r14
    cmp     %r11, %r14                    # compare j with n-1
    jl      .Lj_loop1

    inc     %r13
    cmp     %r10, %r13
    jl      .Li_loop1

    # -------- Second update: A from B --------
    xor     %r13, %r13
.Li_loop2:
    mov     %r13, %rax
    imul    %rsi, %rax
    lea     (%rax,%rsi,1), %r8           # i*n offset
    lea     (%r8,%r15,1), %r9            # (i+1)*n
    lea     (%r8,%r15,-1), %r10          # (i-1)*n (byte offset)

    xor     %r14, %r14
.Lj_loop2:
    mov     %r8, %rax
    add     %r14, %rax                   # i*n+j
    lea     (%rcx,%rax,8), %r11          # address B[i*n+j]
    lea     (%rdx,%rax,8), %rbx          # address A[i*n+j]

    vmovsd  (%r11), %xmm0                # B[i*n+j]
    vmovsd  -8(%r11), %xmm1              # B[i*n+j-1]
    vmovsd  8(%r11), %xmm2               # B[i*n+j+1]
    vmovsd  (%r11,%r15,1), %xmm3         # B[(i+1)*n+j]
    # B[(i-1)*n+j]
    mov     %r8, %rax
    sub     %rsi, %rax
    lea     (%rcx,%rax,8), %rsi_ptr
    mov     %r14, %rdx
    imul    $8, %rdx
    add     %rdx, %rsi_ptr
    vmovsd  (%rsi_ptr), %xmm4            # B[(i-1)*n+j]

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0

    vmovsd  %xmm0, (%rbx)                # A[i*n+j] = result

    inc     %r14
    cmp     %rsi, %r14
    jl      .Lj_loop2

    inc     %r13
    cmp     %r10, %r13
    jl      .Li_loop2

    inc     %r12
    jmp     .Ltloop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.Lscale: .double 0.2
