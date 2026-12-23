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
    xor     %r13, %r13                   # r13 = i counter (1-based)
    mov     $1, %r13

.Li_loop1:
    cmp     %r10, %r13                   # i < n-1
    jge     .Lend_i_loop1

    # Compute base offsets for row i
    mov     %r13, %rax
    imul    %rsi, %rax                   # i*n
    lea     (%rax,%rsi,1), %r8           # (i+1)*n
    lea     (%rax,%rsi,-1), %r9          # (i-1)*n

    xor     %r14, %r14                   # j counter (0-based, offset by 1)
    mov     $1, %r14

.Lj_loop1:
    cmp     %r10, %r14                   # j < n-1
    jge     .Lend_j_loop1

    # Compute address of A[i*n+j]
    mov     %rax, %rbx                   # i*n
    add     %r14, %rbx                   # i*n + j
    lea     (%rdx,%rbx,8), %r11          # &A[i*n+j]

    # Load A values
    vmovsd  (%r11), %xmm0                # A[i*n+j]
    vmovsd  -8(%r11), %xmm1              # A[i*n+j-1]
    vmovsd  8(%r11), %xmm2               # A[i*n+j+1]
    
    # A[(i+1)*n+j] = A[i*n+j + n]
    mov     %rbx, %rdi
    add     %rsi, %rdi
    lea     (%rdx,%rdi,8), %r10
    vmovsd  (%r10), %xmm3                # A[(i+1)*n+j]
    
    # A[(i-1)*n+j] = A[i*n+j - n]
    mov     %rbx, %rdi
    sub     %rsi, %rdi
    lea     (%rdx,%rdi,8), %r10
    vmovsd  (%r10), %xmm4                # A[(i-1)*n+j]

    vaddsd  %xmm1, %xmm0, %xmm0          # A[i*n+j] + A[i*n+j-1]
    vaddsd  %xmm2, %xmm0, %xmm0          # + A[i*n+j+1]
    vaddsd  %xmm3, %xmm0, %xmm0          # + A[(i+1)*n+j]
    vaddsd  %xmm4, %xmm0, %xmm0          # + A[(i-1)*n+j]
    vmulsd  %xmm14, %xmm0, %xmm0         # * 0.2

    # Compute address of B[i*n+j]
    lea     (%rcx,%rbx,8), %r10
    vmovsd  %xmm0, (%r10)                # B[i*n+j] = result

    inc     %r14
    jmp     .Lj_loop1
.Lend_j_loop1:

    inc     %r13
    jmp     .Li_loop1
.Lend_i_loop1:

    # -------- Second update: A from B --------
    mov     $1, %r13

.Li_loop2:
    cmp     %r10, %r13                   # i < n-1
    jge     .Lend_i_loop2

    # Compute base offsets for row i
    mov     %r13, %rax
    imul    %rsi, %rax                   # i*n
    lea     (%rax,%rsi,1), %r8           # (i+1)*n
    lea     (%rax,%rsi,-1), %r9          # (i-1)*n

    mov     $1, %r14

.Lj_loop2:
    cmp     %r10, %r14                   # j < n-1
    jge     .Lend_j_loop2

    # Compute address of B[i*n+j]
    mov     %rax, %rbx                   # i*n
    add     %r14, %rbx                   # i*n + j
    lea     (%rcx,%rbx,8), %r11          # &B[i*n+j]

    # Load B values
    vmovsd  (%r11), %xmm0                # B[i*n+j]
    vmovsd  -8(%r11), %xmm1              # B[i*n+j-1]
    vmovsd  8(%r11), %xmm2               # B[i*n+j+1]
    
    # B[(i+1)*n+j] = B[i*n+j + n]
    mov     %rbx, %rdi
    add     %rsi, %rdi
    lea     (%rcx,%rdi,8), %r10
    vmovsd  (%r10), %xmm3                # B[(i+1)*n+j]
    
    # B[(i-1)*n+j] = B[i*n+j - n]
    mov     %rbx, %rdi
    sub     %rsi, %rdi
    lea     (%rcx,%rdi,8), %r10
    vmovsd  (%r10), %xmm4                # B[(i-1)*n+j]

    vaddsd  %xmm1, %xmm0, %xmm0          # B[i*n+j] + B[i*n+j-1]
    vaddsd  %xmm2, %xmm0, %xmm0          # + B[i*n+j+1]
    vaddsd  %xmm3, %xmm0, %xmm0          # + B[(i+1)*n+j]
    vaddsd  %xmm4, %xmm0, %xmm0          # + B[(i-1)*n+j]
    vmulsd  %xmm14, %xmm0, %xmm0         # * 0.2

    # Compute address of A[i*n+j]
    lea     (%rdx,%rbx,8), %r10
    vmovsd  %xmm0, (%r10)                # A[i*n+j] = result

    inc     %r14
    jmp     .Lj_loop2
.Lend_j_loop2:

    inc     %r13
    jmp     .Li_loop2
.Lend_i_loop2:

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
