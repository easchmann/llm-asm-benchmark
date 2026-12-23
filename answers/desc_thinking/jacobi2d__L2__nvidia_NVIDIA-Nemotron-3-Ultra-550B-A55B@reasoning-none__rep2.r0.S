.text
.globl jacobi2d
.type jacobi2d, @function
.align 32

jacobi2d:
    # void jacobi2d(long tsteps, long n, double *A, double *B)
    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15         # r15 = tsteps
    movq %rsi, %r14         # r14 = n
    movq %rdx, %r12         # r12 = A
    movq %rcx, %r13         # r13 = B

    testq %r15, %r15
    jle .Lend

    movq %r14, %rax
    imulq $8, %rax          # row_stride = n * 8
    movq %rax, %rbp         # rbp = row_stride (bytes)

    leaq (%r14,%r14,4), %rax    # 5*n
    shlq $3, %rax               # 5*n*8
    addq %r12, %rax
    movq %rax, %r8              # r8 = A5n_end

    leaq (%r14,%r14,4), %rax
    shlq $3, %rax
    addq %r13, %rax
    movq %rax, %r9              # r9 = B5n_end

    vbroadcastsd .LC0(%rip), %ymm15   # ymm15 = 0.2

.Ltstep_loop:
    # --- B = stencil(A) ---
    movq %r12, %rax           # rax = A_cur (row i-1)
    leaq (%r12,%rbp), %rdx    # rdx = A_mid (row i)
    leaq (%rdx,%rbp), %rsi    # rsi = A_nxt (row i+1)
    movq %r13, %rdi           # rdi = B_dst (row i)
    movq $1, %rbx             # i = 1

.Lrow_loop_B:
    movq %rax, %r10
    movq %rdx, %r11
    movq %rsi, %rcx
    addq $8, %r10
    addq $8, %r11
    addq $8, %rcx
    movq $1, %r8              # j = 1

.Lcol_loop_B:
    vmovupd (%r10), %ymm0
    vaddpd (%r11), %ymm0, %ymm0
    vaddpd (%rcx), %ymm0, %ymm0
    vaddpd 8(%r11), %ymm0, %ymm0
    vaddpd -8(%r11), %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)

    addq $32, %r10
    addq $32, %r11
    addq $32, %rcx
    addq $32, %rdi
    addq $4, %r8
    cmpq %r14, %r8
    jl .Lcol_loop_B

    addq %rbp, %rax
    addq %rbp, %rdx
    addq %rbp, %rsi
    addq %rbp, %rdi
    incq %rbx
    cmpq %r14, %rbx
    jl .Lrow_loop_B

    # --- A = stencil(B) ---
    movq %r13, %rax           # rax = B_cur
    leaq (%r13,%rbp), %rdx    # rdx = B_mid
    leaq (%rdx,%rbp), %rsi    # rsi = B_nxt
    movq %r12, %rdi           # rdi = A_dst
    movq $1, %rbx             # i = 1

.Lrow_loop_A:
    movq %rax, %r10
    movq %rdx, %r11
    movq %rsi, %rcx
    addq $8, %r10
    addq $8, %r11
    addq $8, %rcx
    movq $1, %r8              # j = 1

.Lcol_loop_A:
    vmovupd (%r10), %ymm0
    vaddpd (%r11), %ymm0, %ymm0
    vaddpd (%rcx), %ymm0, %ymm0
    vaddpd 8(%r11), %ymm0, %ymm0
    vaddpd -8(%r11), %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)

    addq $32, %r10
    addq $32, %r11
    addq $32, %rcx
    addq $32, %rdi
    addq $4, %r8
    cmpq %r14, %r8
    jl .Lcol_loop_A

    addq %rbp, %rax
    addq %rbp, %rdx
    addq %rbp, %rsi
    addq %rbp, %rdi
    incq %rbx
    cmpq %r14, %rbx
    jl .Lrow_loop_A

    decq %r15
    jne .Ltstep_loop

.Lend:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 32
.LC0:
    .double 0.2

.size jacobi2d, .-jacobi2d
