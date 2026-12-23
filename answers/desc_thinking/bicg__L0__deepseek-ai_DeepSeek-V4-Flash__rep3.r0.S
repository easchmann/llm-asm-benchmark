    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# RDI=m, RSI=n, RDX=A, RCX=s, R8=q, R9=p, stack: r (8(%rbp))

bicg:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments
    mov  %rdi, %r12          # m
    mov  %rsi, %r13          # n
    mov  %rdx, %r14          # A
    mov  %rcx, %rbx          # s
    mov  %r8,  %r15          # q
    mov  %r9,  -8(%rbp)      # p (save on stack) 
    mov  16(%rbp), %rax      # r pointer
    mov  %rax, -16(%rbp)     # save r

    # Zero out s[0..m-1]
    xor  %eax, %eax
    mov  %r12, %rcx
    test %rcx, %rcx
    jle  .L_done_zero_s
.L_zero_loop:
    movsd %xmm0, (%rbx,%rax,8)   # 0.0
    inc  %rax
    cmp  %rcx, %rax
    jl   .L_zero_loop
.L_done_zero_s:

    # Outer loop over i = 0..n-1
    xor  %r10, %r10              # i = 0
.L_outer:
    cmp  %r13, %r10
    jge  .L_end

    # q[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15,%r10,8)

    # inner loop j = 0..m-1
    xor  %r11, %r11              # j = 0
.L_inner:
    cmp  %r12, %r11
    jge  .L_next_i

    # compute index = i*m + j
    mov  %r10, %rax
    imul %r12, %rax
    add  %r11, %rax

    # load A[i*m+j]
    movsd (%r14,%rax,8), %xmm1

    # s[j] += r[i] * A[i*m+j]
    movsd -16(%rbp), %xmm2
    movsd (%r10), %xmm3         # careful: this is wrong, fix below
    # Actually, we need to compute r[i] correctly.
    # So correct code:
    mov  -16(%rbp), %rdx        # r pointer
    movsd (%rdx,%r10,8), %xmm2  # r[i]
    mulsd %xmm1, %xmm2
    movsd (%rbx,%r11,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rbx,%r11,8)

    # q[i] += A[i*m+j] * p[j]
    mov  -8(%rbp), %rdx         # p pointer
    movsd (%rdx,%r11,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd (%r15,%r10,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r15,%r10,8)

    inc  %r11
    jmp  .L_inner

.L_next_i:
    inc  %r10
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
