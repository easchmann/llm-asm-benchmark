.text
.globl bicg
# Arguments:
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, rsp+8 = r
# A is n x m row-major: A[i*m + j]
bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %rbx          # s
    movq %r8,  %r15          # q
    movq %r9,  %r10          # p (saved pointer)
    movq 48(%rbp), %r11      # r (after 6 pushes + rbp = 48 bytes from rsp)

    # zero s[0..m-1]
    xorps %xmm0, %xmm0
    movq %rbx, %rdx
    movq %r12, %rcx
.Lzero_s:
    movss %xmm0, (%rdx)
    addq $4, %rdx
    decq %rcx
    jnz .Lzero_s

    # zero q[0..n-1]
    movq %r15, %rdx
    movq %r13, %rcx
.Lzero_q:
    movss %xmm0, (%rdx)
    addq $4, %rdx
    decq %rcx
    jnz .Lzero_q

    # Compute q = A p : for i in 0..n-1, sum over j: A[i*m + j] * p[j]
    xorl %esi, %esi          # i = 0
.Lq_loop:
    cmpq %r13, %rsi
    jge .Lq_done
    xorps %xmm0, %xmm0       # acc = 0
    # compute A row offset = i * m
    movq %rsi, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,4), %rcx  # row_ptr = A + i*m
    xorl %edi, %edi          # j = 0
.Lq_inner:
    cmpq %r12, %rdi
    jge .Lq_store
    movss (%rcx,%rdi,4), %xmm1    # A[i*m + j]
    movss (%r10,%rdi,4), %xmm2    # p[j]
    mulss %xmm2, %xmm1
    addss %xmm1, %xmm0
    incq %rdi
    jmp .Lq_inner
.Lq_store:
    movss %xmm0, (%r15,%rsi,4)
    incq %rsi
    jmp .Lq_loop
.Lq_done:

    # Compute s = A^T r : for j in 0..m-1, sum over i: A[i*m + j] * r[i]
    xorl %esi, %esi          # j = 0
.Ls_loop:
    cmpq %r12, %rsi
    jge .Ls_done
    xorps %xmm0, %xmm0       # acc = 0
    xorl %edi, %edi          # i = 0
.Ls_inner:
    cmpq %r13, %rdi
    jge .Ls_store
    movq %rdi, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    movss (%r14,%rax,4), %xmm1    # A[i*m + j]
    movss (%r11,%rdi,4), %xmm2    # r[i]
    mulss %xmm2, %xmm1
    addss %xmm1, %xmm0
    incq %rdi
    jmp .Ls_inner
.Ls_store:
    movss %xmm0, (%rbx,%rsi,4)
    incq %rsi
    jmp .Ls_loop
.Ls_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
