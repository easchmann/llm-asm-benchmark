    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# RDI=m, RSI=n, RDX=A, RCX=s, R8=q, R9=p, stack: r at 16(%rbp)

bicg:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments in callee-saved registers
    mov  %rdi, %r12          # m
    mov  %rsi, %r13          # n
    mov  %rdx, %r14          # A
    mov  %rcx, %rbx          # s
    mov  %r8,  %r15          # q
    mov  %r9,  %r10          # p  (free to use)
    mov  16(%rbp), %r11      # r  (free to use)

    # Zero out s[0..m-1]
    xor  %eax, %eax
    test %r12, %r12
    jle  .L_done_zero_s
.L_zero_loop:
    movsd %xmm0, (%rbx,%rax,8)
    inc  %rax
    cmp  %r12, %rax
    jl   .L_zero_loop
.L_done_zero_s:

    # Outer loop over i = 0..n-1
    xor  %r8, %r8              # i = 0  (use caller-saved, free to clobber)
.L_outer:
    cmp  %r13, %r8
    jge  .L_end

    # q[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15,%r8,8)

    # Load r[i] once per outer iteration
    movsd (%r11,%r8,8), %xmm6   # r[i]

    # inner loop j = 0..m-1
    xor  %r9, %r9              # j = 0  (use caller-saved)
.L_inner:
    cmp  %r12, %r9
    jge  .L_next_i

    # compute index = i*m + j
    mov  %r8, %rax
    imul %r12, %rax
    add  %r9, %rax

    # load A[i*m+j]
    movsd (%r14,%rax,8), %xmm1

    # s[j] += r[i] * A[i*m+j]
    mulsd %xmm1, %xmm6         # r[i]*A
    movsd (%rbx,%r9,8), %xmm2
    addsd %xmm6, %xmm2
    movsd %xmm2, (%rbx,%r9,8)

    # q[i] += A[i*m+j] * p[j]
    movsd (%r10,%r9,8), %xmm3  # p[j]
    mulsd %xmm1, %xmm3
    movsd (%r15,%r8,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r15,%r8,8)

    inc  %r9
    jmp  .L_inner

.L_next_i:
    inc  %r8
    jmp  .L_outer

.L_end:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size bicg, .-bicg
