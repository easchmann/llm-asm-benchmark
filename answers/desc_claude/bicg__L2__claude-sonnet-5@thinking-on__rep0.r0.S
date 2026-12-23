    .text
    .globl bicg
    .type bicg,@function
bicg:
    # void bicg(long m, long n, const double *A, double *s,
    #           double *q, const double *p, const double *r)
    # rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+8 at entry]=r

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r10      # r10 = m
    movq    %rsi, %r11      # r11 = n
    movq    %rdx, %rbx      # rbx = A
    movq    %rcx, %r12      # r12 = s
    movq    %r8,  %r13      # r13 = q
    movq    %r9,  %r14      # r14 = p
    movq    56(%rsp), %r15  # r15 = r  (6 pushes = 48 bytes + 8 for return addr)

    # zero out s[0..m-1]
    xorq    %rax, %rax
.Lzero_loop:
    cmpq    %r10, %rax
    jge     .Lzero_done
    pxor    %xmm0, %xmm0
    movsd   %xmm0, (%r12,%rax,8)
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    xorq    %rbp, %rbp      # rbp = i
.Louter_loop:
    cmpq    %r11, %rbp
    jge     .Louter_done

    movq    %rbp, %rax
    imulq   %r10, %rax           # rax = i*m
    leaq    (%rbx,%rax,8), %rsi  # rsi = &A[i*m]  (row pointer)

    pxor    %xmm1, %xmm1         # accumulator for dot(A_i, p)
    movsd   (%r15,%rbp,8), %xmm4 # xmm4 = r[i]

    xorq    %rcx, %rcx           # rcx = j
.Linner_loop:
    cmpq    %r10, %rcx
    jge     .Linner_done

    movsd   (%rsi,%rcx,8), %xmm0    # A[i,j]
    movsd   (%r14,%rcx,8), %xmm2    # p[j]
    mulsd   %xmm0, %xmm2            # p[j]*A[i,j]
    addsd   %xmm2, %xmm1            # q_acc += p[j]*A[i,j]

    movsd   %xmm4, %xmm5            # r[i]
    mulsd   %xmm0, %xmm5            # r[i]*A[i,j]
    movsd   (%r12,%rcx,8), %xmm6    # s[j]
    addsd   %xmm5, %xmm6            # s[j] += r[i]*A[i,j]
    movsd   %xmm6, (%r12,%rcx,8)    # store s[j]

    incq    %rcx
    jmp     .Linner_loop
.Linner_done:

    movsd   %xmm1, (%r13,%rbp,8)    # q[i] = dot
    incq    %rbp
    jmp     .Louter_loop
.Louter_done:

    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size bicg,.-bicg
