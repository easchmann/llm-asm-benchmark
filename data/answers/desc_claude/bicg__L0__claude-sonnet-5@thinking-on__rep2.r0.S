.globl bicg
.type bicg,@function
bicg:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    // rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    movq %rdi, %rbx      // rbx = m
    movq %rsi, %r12      // r12 = n
    movq %rdx, %r13      // r13 = A
    movq %rcx, %r14      // r14 = s
    movq %r8, %r15       // r15 = q
    movq %r9, %rbp       // rbp = p
    movq 56(%rsp), %r9   // r9 = r (7th arg, passed on stack)

    // zero s[0..m-1]
    xorq %rax, %rax
.zero_s_loop:
    cmpq %rbx, %rax
    jge .zero_s_done
    movq $0, (%r14,%rax,8)
    incq %rax
    jmp .zero_s_loop
.zero_s_done:

    xorq %r10, %r10      // i = 0
.outer_loop:
    cmpq %r12, %r10
    jge .outer_done

    movsd (%r9,%r10,8), %xmm1   // xmm1 = r[i]

    movq %r10, %rax
    imulq %rbx, %rax            // rax = i*m
    leaq (%r13,%rax,8), %rcx    // rcx = &A[i*m]

    xorps %xmm2, %xmm2          // accumulator for q[i]

    xorq %r8, %r8                // j = 0
.inner_loop:
    cmpq %rbx, %r8
    jge .inner_done

    movsd (%rcx,%r8,8), %xmm0    // A[i*m+j]
    movsd %xmm0, %xmm4           // keep a copy

    mulsd %xmm1, %xmm0           // r[i] * A[i*m+j]
    movsd (%r14,%r8,8), %xmm3    // s[j]
    addsd %xmm0, %xmm3
    movsd %xmm3, (%r14,%r8,8)    // s[j] = s[j] + r[i]*A[i*m+j]

    movsd (%rbp,%r8,8), %xmm5    // p[j]
    mulsd %xmm5, %xmm4           // A[i*m+j]*p[j]
    addsd %xmm4, %xmm2           // accumulate into q[i]

    incq %r8
    jmp .inner_loop
.inner_done:

    movsd %xmm2, (%r15,%r10,8)   // q[i] = sum

    incq %r10
    jmp .outer_loop
.outer_done:

    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size bicg,.-bicg
