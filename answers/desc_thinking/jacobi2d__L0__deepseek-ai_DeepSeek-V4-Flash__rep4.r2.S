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
    vbroadcastsd .Lscale, %ymm14          # ymm14 = 0.2 broadcast

    # Prepare loop counts
    mov     %rsi, %r9                    # r9 = n
    sub     $2, %r9                      # r9 = n-2 (inner loop count, unused directly)
    mov     %rsi, %r10
    sub     $1, %r10                     # r10 = n-1 (bound for i and j)

    # Row stride in bytes = n * 8
    mov     %rsi, %rax
    shl     $3, %rax
    mov     %rax, %r15                   # r15 = row stride bytes

    xor     %r12, %r12                   # t counter

.Ltloop:
    cmpq    %rdi, %r12
    jge     .Ldone

    # -------- First update: B from A --------
    mov     $1, %r13                     # i = 1

.Li_loop1:
    cmp     %r10, %r13
    jge     .Lend_i_loop1

    # Compute i*n
    mov     %r13, %rax
    imul    %rsi, %rax                   # rax = i*n

    mov     $1, %r14                     # j = 1

.Lj_loop1:
    cmp     %r10, %r14
    jge     .Lend_j_loop1

    # Base index = i*n + j
    mov     %rax, %rbx
    add     %r14, %rbx                   # rbx = i*n + j

    # Address of A[i*n+j]
    lea     (%rdx,%rbx,8), %r11

    # Load A[i*n+j], A[i*n+j-1], A[i*n+j+1]
    vmovsd  (%r11), %xmm0
    vmovsd  -8(%r11), %xmm1
    vmovsd  8(%r11), %xmm2

    # A[(i+1)*n+j] = A[i*n+j + n]
    mov     %rbx, %rdi
    add     %rsi, %rdi
    lea     (%rdx,%rdi,8), %r10
    vmovsd  (%r10), %xmm3

    # A[(i-1)*n+j] = A[i*n+j - n]
    mov     %rbx, %rdi
    sub     %rsi, %rdi
    lea     (%rdx,%rdi,8), %r10
    vmovsd  (%r10), %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0

    # Store to B[i*n+j]
    lea     (%rcx,%rbx,8), %r10
    vmovsd  %xmm0, (%r10)

    inc     %r14
    jmp     .Lj_loop1
.Lend_j_loop1:

    inc     %r13
    jmp     .Li_loop1
.Lend_i_loop1:

    # -------- Second update: A from B --------
    mov     $1, %r13

.Li_loop2:
    cmp     %r10, %r13
    jge     .Lend_i_loop2

    mov     %r13, %rax
    imul    %rsi, %rax                   # rax = i*n

    mov     $1, %r14

.Lj_loop2:
    cmp     %r10, %r14
    jge     .Lend_j_loop2

    mov     %rax, %rbx
    add     %r14, %rbx                   # rbx = i*n + j

    lea     (%rcx,%rbx,8), %r11          # &B[i*n+j]

    vmovsd  (%r11), %xmm0
    vmovsd  -8(%r11), %xmm1
    vmovsd  8(%r11), %xmm2

    mov     %rbx, %rdi
    add     %rsi, %rdi
    lea     (%rcx,%rdi,8), %r10
    vmovsd  (%r10), %xmm3

    mov     %rbx, %rdi
    sub     %rsi, %rdi
    lea     (%rcx,%rdi,8), %r10
    vmovsd  (%r10), %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0

    lea     (%rdx,%rbx,8), %r10
    vmovsd  %xmm0, (%r10)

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
