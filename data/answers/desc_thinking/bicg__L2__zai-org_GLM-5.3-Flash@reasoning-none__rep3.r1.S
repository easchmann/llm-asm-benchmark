# ============================================================================
#  void bicg(long m, long n, const double *A, double *s, double *q,
#            const double *p, const double *r)
#
#  s[j] = sum_i A[i*m+j] * r[i]        ( s = A^T r,  j = 0..m-1 )
#  q[i] = sum_j A[i*m+j] * p[j]        ( q = A p,   i = 0..n-1 )
#
#  A: n x m row-major.  Two independent passes over A:
#     1) zero s, then for each row i:  s += r[i] * row(i)
#     2) for each row i:  q[i] = dot( row(i), p )
#
#  GNU assembler / AT&T syntax / SysV AMD64 ABI.  SSE2/AVX/AVX2 only.
#
#  Arguments on entry:
#     m  -> %rdi,  n -> %rsi,  A -> %rdx,  s -> %rcx,
#     q  -> %r8,   p -> %r9,   r -> 8(%rsp)  (7th argument, on the stack)
#
#  Register map (callee-saved ones are pushed):
#     %rbx = m      %r12 = n        %r13 = A base (static)
#     %r14 = p      %r15 = r        %r10 = m & ~3 (quad bound)
#     %r9  = m & ~1 (pair bound)    %r11 = row counter
#     %rdx = current row of A       %rax = column index j
#     %rcx = s base (pass 1)        %r8  = q running pointer (pass 2)
# ============================================================================

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        endbr64

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              # %rbx = m
        movq    %rsi, %r12              # %r12 = n (number of rows)
        movq    %rdx, %r13              # %r13 = A base address
        movq    %r9,  %r14              # %r14 = p (copy; %r9 reused below)
        movq    48(%rsp), %r15          # %r15 = r (arg at entry 8(%rsp), +5*8)

        movq    %rbx, %r10
        andq    $-4, %r10               # %r10 = m & ~3 : quad-block bound
        movq    %rbx, %r9
        andq    $-2, %r9                # %r9  = m & ~1 : pair-block bound

        # ==================== pass 1 :  s = A^T r ====================

        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lzero_vec:                             # zero 4-doubles blocks of s
        cmpq    %r10, %rax
        jae     .Lzero_tail
        vmovupd %ymm0, (%rcx,%rax,8)    # s[j..j+3] = 0
        addq    $4, %rax
        jmp     .Lzero_vec
.Lzero_tail:                            # zero remaining s[j]
        cmpq    %rbx, %rax
        jae     .Ls_start
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzero_tail

.Ls_start:
        movq    %r12, %r11              # row counter = n
        testq   %r11, %r11
        je      .Lq_start
.Ls_row:
        vbroadcastsd (%r15), %ymm15     # ymm15 = r[i]
        xorl    %eax, %eax              # j = 0
.Ls_vec:
        cmpq    %r10, %rax
        jae     .Ls_tail
        vmovupd (%rdx,%rax,8), %ymm2    # A[i][j..j+3]
        vmulpd  %ymm15, %ymm2, %ymm4    # r[i] * A[i][j..j+3]
        vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rcx,%rax,8)    # s[j..j+3] += r[i] * A[..]
        addq    $4, %rax
        jmp     .Ls_vec
.Ls_tail:
        cmpq    %rbx, %rax
        jae     .Ls_next
        vmovsd  (%rdx,%rax,8), %xmm5    # A[i][j]
        vmulsd  %xmm15, %xmm5, %xmm5    # * r[i]
        vaddsd  (%rcx,%rax,8), %xmm5, %xmm5   # + s[j]
        vmovsd  %xmm5, (%rcx,%rax,8)    # s[j] += r[i] * A[i][j]
        incq    %rax
        jmp     .Ls_tail
.Ls_next:
        leaq    (%rdx,%rbx,8), %rdx     # advance A by one row (m doubles)
        addq    $8, %r15                # next r[i]
        decq    %r11
        jnz     .Ls_row

        # ==================== pass 2 :  q = A p ====================

.Lq_start:
        movq    %r13, %rdx              # A row walker back to the base
        movq    %r12, %r11
        testq   %r11, %r11
        je      .Ldone
.Lq_row:
        vxorpd  %xmm1, %xmm1, %xmm1     # pair accumulator = 0
        xorl    %eax, %eax              # j = 0
.Lq_vec:                                # 2-double blocks
        cmpq    %r9, %rax
        jae     .Lq_pair_done
        vmovupd (%rdx,%rax,8), %xmm3    # A[i][j..j+1]
        vmovupd (%r14,%rax,8), %xmm4    # p[j..j+1]
        vmulpd  %xmm4, %xmm3, %xmm3     # A * p (pairwise)
        vaddpd  %xmm3, %xmm1, %xmm1     # accumulator += pair
        addq    $2, %rax
        jmp     .Lq_vec
.Lq_pair_done:                          # fold the two lanes together
        vunpckhpd %xmm1, %xmm1, %xmm3   # xmm3 = [high lane, high lane]
        vaddsd  %xmm3, %xmm1, %xmm1     # lane0 = lane0 + lane1 = block total
.Lq_tail:                               # remaining 0..1 columns, scalar
        cmpq    %rbx, %rax
        jae     .Lq_store
        vmovsd  (%rdx,%rax,8), %xmm3    # A[i][j]
        vmulsd  (%r14,%rax,8), %xmm3, %xmm3   # * p[j]
        vaddsd  %xmm3, %xmm1, %xmm1     # total += A[i][j] * p[j]
        incq    %rax
        jmp     .Lq_tail
.Lq_store:
        vmovsd  %xmm1, (%r8)            # q[i] = total
        addq    $8, %r8                 # next q element
        leaq    (%rdx,%rbx,8), %rdx     # advance A by one row
        decq    %r11
        jnz     .Lq_row

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
