# atax - x86-64 Linux, System V ABI, AT&T syntax
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)

    .text
    .globl atax
    .type atax, @function

atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # rbx = y
    # r14 = tmp  (note: we use r14 for tmp, and A is in... let me re-read)
    # Actually: m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9
    
    movq    %rdi, %r12   # r12 = m
    movq    %rsi, %r13   # r13 = n
    movq    %rdx, %r14   # r14 = A
    movq    %rcx, %r15   # r15 = x
    movq    %r8,  %rbx   # rbx = y
    movq    %r9,  %r14   # Wait, this overwrites A! Let me fix.

    # Let me use:
    # r12 = m
    # r13 = n  
    # r14 = A
    # r15 = x
    # rbx = y
    # rdi = tmp (we can reuse rdi since it's caller-saved and we've saved what we need)
    
    movq    %rdi, %r12   # r12 = m
    movq    %rsi, %r13   # r13 = n
    movq    %rdx, %r14   # r14 = A
    movq    %rcx, %r15   # r15 = x
    movq    %r8,  %rbx   # rbx = y
    # r9 = tmp, keep in r9? No, r9 is caller-saved too. Let me use r12 for tmp? 
    # Actually, let me just store tmp in a register. I'll use rbx... no rbx is y.
    # Let me use: r12=m, r13=n, r14=A, r15=x, rbx=y, and tmp in... 
    # I can keep tmp in rdi since rdi was the first arg (m) and I've already saved it to r12.
    
    movq    %r9, %rdi    # rdi = tmp

    # --- Zero out y[0..n-1] ---
    # y is in rbx, n is in r13
    movq    %rbx, %rax       # rax = pointer to y
    movq    %r13, %rcx       # rcx = n
    testq   %rcx, %rcx
    je      .Lzero_done
.Lzero_loop:
    xorpd   %xmm0, %xmm0
    movlpd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jne     .Lzero_loop
.Lzero_done:

    # --- Main loop: for i = 0 to m-1 ---
    testq   %r12, %r12
    je      .Ldone_outer

    xorl    %r11d, %r11d   # r11 = i = 0

.Louter_loop:
    # Compute row pointer: &A[i][0] = A + i * n * 8
    movq    %r13, %rax
    imulq   %r11, %rax
    salq    $3, %rax
    addq    %r14, %rax       # rax = &A[i][0]

    # Compute tmp[i] = sum_j A[i][j] * x[j]
    xorpd   %xmm0, %xmm0     # accumulator
    movq    %r13, %rcx       # j counter
    testq   %rcx, %rcx
    jle     .Linner_done

.Linner_loop:
    # A[i][j] = *(rax + rcx*8)
    leaq    (%rax, %rcx, 8), %r10
    movlpd  (%r10), %xmm1

    # x[j] = *(r15 + rcx*8)
    leaq    (%r15, %rcx, 8), %r10
    movlpd  (%r10), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Linner_loop

.Linner_done:
    # Save tmp[i]
    leaq    (%rdi, %r11, 8), %r10
    movsd   %xmm0, (%r10)

    # Update y[j] += A[i][j] * tmp[i] for j = 0 to n-1
    movq    %r13, %rcx
    testq   %rcx, %rcx
    jle     .Ly_done

    # rax still holds &A[i][0]
    # xmm0 holds tmp[i]
    # We need to multiply A[i][j] * tmp[i] and add to y[j]

.Ly_loop:
    # A[i][j] = *(rax + rcx*8)
    leaq    (%rax, %rcx, 8), %r10
    movsd   (%r10), %xmm1

    # xmm1 = A[i][j] * tmp[i]
    mulsd   %xmm0, %xmm1

    # y[j] += xmm1
    leaq    (%rbx, %rcx, 8), %r10
    movsd   (%r10), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r10)

    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Ly_loop

.Ly_done:
    incq    %r11
    cmpq    %r12, %r11
    jl      .Louter_loop

.Ldone_outer:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
