    .globl jacobi2d

    .section .rodata
    .align 8
.Lconst_02:
    .double 0.2

    .text
    .type jacobi2d, @function
jacobi2d:
    # void jacobi2d(long tsteps, long n, double *A, double *B)
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov  %rdi, %r15        # r15 = tsteps (loop counter)
    mov  %rsi, %r14        # r14 = n
    mov  %rdx, %r12        # r12 = A
    mov  %rcx, %r13        # r13 = B

    lea  -2(%r14), %rbp    # rbp = n-2  (inclusive upper bound for i,j; i,j start at 1)

    mov  %r14, %r11
    shl  $3, %r11          # r11 = n*8  (row stride in bytes)

    movsd .Lconst_02(%rip), %xmm15   # xmm15 = 0.2 (constant kept across loops)

    test %r15, %r15
    jle  .Ldone

.Ltstep_loop:
    # -------------------- Phase 1: src = A (r12), dst = B (r13) --------------------
    mov  %r12, %r8         # r8  = pointer to row (i-1), start row 0
    mov  %r8,  %r9
    add  %r11, %r9         # r9  = pointer to row i,     start row 1
    mov  %r9,  %r10
    add  %r11, %r10        # r10 = pointer to row (i+1), start row 2
    mov  %r13, %rbx
    add  %r11, %rbx        # rbx = pointer to dst row i, start row 1

    mov  $1, %rax          # rax = i
.Lphase1_outer:
    cmp  %rbp, %rax
    jg   .Lphase1_outer_end

    mov  $1, %rcx          # rcx = j
.Lphase1_inner:
    cmp  %rbp, %rcx
    jg   .Lphase1_inner_end

    lea  (%r9,%rcx,8), %rsi
    movsd (%rsi), %xmm0        # src_i[j]
    movsd -8(%rsi), %xmm1      # src_i[j-1]
    addsd %xmm1, %xmm0
    movsd 8(%rsi), %xmm1       # src_i[j+1]
    addsd %xmm1, %xmm0
    lea  (%r8,%rcx,8), %rdi
    movsd (%rdi), %xmm1        # src_{i-1}[j]
    addsd %xmm1, %xmm0
    lea  (%r10,%rcx,8), %rdi
    movsd (%rdi), %xmm1        # src_{i+1}[j]
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    lea  (%rbx,%rcx,8), %rdi
    movsd %xmm0, (%rdi)

    inc  %rcx
    jmp  .Lphase1_inner
.Lphase1_inner_end:

    add  %r11, %r8
    add  %r11, %r9
    add  %r11, %r10
    add  %r11, %rbx
    inc  %rax
    jmp  .Lphase1_outer
.Lphase1_outer_end:

    # -------------------- Phase 2: src = B (r13), dst = A (r12) --------------------
    mov  %r13, %r8
    mov  %r8,  %r9
    add  %r11, %r9
    mov  %r9,  %r10
    add  %r11, %r10
    mov  %r12, %rbx
    add  %r11, %rbx

    mov  $1, %rax
.Lphase2_outer:
    cmp  %rbp, %rax
    jg   .Lphase2_outer_end

    mov  $1, %rcx
.Lphase2_inner:
    cmp  %rbp, %rcx
    jg   .Lphase2_inner_end

    lea  (%r9,%rcx,8), %rsi
    movsd (%rsi), %xmm0
    movsd -8(%rsi), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rsi), %xmm1
    addsd %xmm1, %xmm0
    lea  (%r8,%rcx,8), %rdi
    movsd (%rdi), %xmm1
    addsd %xmm1, %xmm0
    lea  (%r10,%rcx,8), %rdi
    movsd (%rdi), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    lea  (%rbx,%rcx,8), %rdi
    movsd %xmm0, (%rdi)

    inc  %rcx
    jmp  .Lphase2_inner
.Lphase2_inner_end:

    add  %r11, %r8
    add  %r11, %r9
    add  %r11, %r10
    add  %r11, %rbx
    inc  %rax
    jmp  .Lphase2_outer
.Lphase2_outer_end:

    dec  %r15
    jnz  .Ltstep_loop

.Ldone:
    pop  %rbp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size jacobi2d, .-jacobi2d
