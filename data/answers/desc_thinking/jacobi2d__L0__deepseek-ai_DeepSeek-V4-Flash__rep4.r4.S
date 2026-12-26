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

    # Save original tsteps in a callee-saved register
    mov     %rdi, %r12          # r12 = tsteps (loop counter)
    
    # Constants
    movsd   .Lscale(%rip), %xmm15   # xmm15 = 0.2
    
    # Prepare loop bounds
    mov     %rsi, %r13          # r13 = n (saved)
    sub     $1, %r13            # r13 = n-1 (bound for i and j)

    # Row stride in bytes = n * 8
    mov     %rsi, %rax
    shl     $3, %rax
    mov     %rax, %r14          # r14 = row stride bytes

    xor     %r8d, %r8d          # r8 = t counter

.Ltloop:
    cmp     %r12, %r8
    jge     .Ldone

    # -------- First update: B from A --------
    mov     $1, %r9             # r9 = i = 1

.Li_loop1:
    cmp     %r13, %r9
    jge     .Lend_i_loop1

    # Compute i*n
    mov     %r9, %rax
    imul    %rsi, %rax          # rax = i*n

    mov     $1, %r10            # r10 = j = 1

.Lj_loop1:
    cmp     %r13, %r10
    jge     .Lend_j_loop1

    # Base index = i*n + j
    mov     %rax, %rbx
    add     %r10, %rbx          # rbx = i*n + j

    # Address of A[i*n+j]
    lea     (%rdx,%rbx,8), %r11

    # Load A[i*n+j], A[i*n+j-1], A[i*n+j+1]
    movsd   (%r11), %xmm0
    movsd   -8(%r11), %xmm1
    movsd   8(%r11), %xmm2

    # A[(i+1)*n+j] = A[i*n+j + n]
    lea     (%r11,%r14), %r15
    movsd   (%r15), %xmm3

    # A[(i-1)*n+j] = A[i*n+j - n]
    lea     (%r11,%r14), %r15
    sub     %r14, %r15
    sub     %r14, %r15
    movsd   (%r15), %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0   # multiply by 0.2

    # Store to B[i*n+j]
    lea     (%rcx,%rbx,8), %r11
    movsd   %xmm0, (%r11)

    inc     %r10
    jmp     .Lj_loop1
.Lend_j_loop1:

    inc     %r9
    jmp     .Li_loop1
.Lend_i_loop1:

    # -------- Second update: A from B --------
    mov     $1, %r9

.Li_loop2:
    cmp     %r13, %r9
    jge     .Lend_i_loop2

    mov     %r9, %rax
    imul    %rsi, %rax          # rax = i*n

    mov     $1, %r10

.Lj_loop2:
    cmp     %r13, %r10
    jge     .Lend_j_loop2

    mov     %rax, %rbx
    add     %r10, %rbx          # rbx = i*n + j

    lea     (%rcx,%rbx,8), %r11  # &B[i*n+j]

    movsd   (%r11), %xmm0
    movsd   -8(%r11), %xmm1
    movsd   8(%r11), %xmm2

    lea     (%r11,%r14), %r15
    movsd   (%r15), %xmm3

    lea     (%r11,%r14), %r15
    sub     %r14, %r15
    sub     %r14, %r15
    movsd   (%r15), %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0

    lea     (%rdx,%rbx,8), %r11
    movsd   %xmm0, (%r11)

    inc     %r10
    jmp     .Lj_loop2
.Lend_j_loop2:

    inc     %r9
    jmp     .Li_loop2
.Lend_i_loop2:

    inc     %r8
    jmp     .Ltloop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.Lscale: .double 0.2
