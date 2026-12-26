# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# s[j] = 0 initially, then per row i:
#   q[i] = sum_j A[i*m+j] * p[j]
#   s[j] += r[i] * A[i*m+j]
#
# Uses AVX (no AVX-512). One pass over each row computes both q[i]
# and the s update, since both need A[i][j].

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14                 # 5 pushes: rsp now 16-byte aligned

        movq    %rdi, %r12           # r12 = m
        movq    %rsi, %r13           # r13 = n (row loop counter)
        movq    48(%rsp), %rbx       # rbx = r  (7th arg on stack)
        movq    %rcx, %r14           # r14 = s (base, restored every row)
        vxorpd  %ymm15, %ymm15, %ymm15   # zero constant

# ---- zero s[0..m-1] ------------------------------------------------
        movq    %r12, %rax           # count = m
        movq    %r14, %r10           # dst pointer
.Lzero_vec:
        cmpq    $4, %rax
        jb      .Lzero_tail
        vmovupd %ymm15, (%r10)
        addq    $32, %r10
        subq    $4, %rax
        jmp     .Lzero_vec
.Lzero_tail:
        testq   %rax, %rax
        je      .Lzero_done
        vmovsd  %xmm15, (%r10)
        addq    $8, %r10
        decq    %rax
        jmp     .Lzero_tail
.Lzero_done:

# ---- main row loop --------------------------------------------------
# rdx = current row of A (advances by 8*m per row, ends at next row)
# r8  = q (advances one element per row)
# rbx = r (advances one element per row)
.Lrow:
        vbroadcastsd (%rbx), %ymm5   # ymm5 = r[i] in all lanes
        vxorpd  %ymm0, %ymm0, %ymm0  # acc0 (dot product, lanes 0-3)
        vxorpd  %ymm1, %ymm1, %ymm1  # acc1 (dot product, second block)
        vxorpd  %xmm2, %xmm2, %xmm2  # scalar tail accumulator
        movq    %r9,  %r11           # r11 = p + j
        movq    %r14, %rcx           # rcx = s + j
        movq    %r12, %rax           # rax = j remaining

        # -- 8 elements per iteration (two AVX accumulators) --
.Lcol8:
        cmpq    $8, %rax
        jb      .Lcol4
        vmovupd (%rdx),  %ymm3       # A[i][j..j+3]
        vmovupd 32(%rdx), %ymm6      # A[i][j+4..j+7]
        vmovupd (%r11),  %ymm4       # p[j..j+3]
        vmovupd 32(%r11), %ymm7      # p[j+4..j+7]
        vmulpd  %ymm3, %ymm4, %ymm4  # A*p
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0  # acc0 += A*p
        vaddpd  %ymm7, %ymm1, %ymm1  # acc1 += A*p
        vmulpd  %ymm5, %ymm3, %ymm3  # r[i]*A
        vmulpd  %ymm5, %ymm6, %ymm6
        vmovupd (%rcx),  %ymm4       # s[j..j+3]
        vmovupd 32(%rcx), %ymm7      # s[j+4..j+7]
        vaddpd  %ymm3, %ymm4, %ymm4  # s += r[i]*A
        vaddpd  %ymm6, %ymm7, %ymm7
        vmovupd %ymm4, (%rcx)
        vmovupd %ymm7, 32(%rcx)
        addq    $64, %rdx
        addq    $64, %r11
        addq    $64, %rcx
        subq    $8, %rax
        jmp     .Lcol8

        # -- 4 elements per iteration --
.Lcol4:
        cmpq    $4, %rax
        jb      .Ltail
        vmovupd (%rdx), %ymm3        # A[i][j..j+3]
        vmovupd (%r11), %ymm4        # p[j..j+3]
        vmulpd  %ymm3, %ymm4, %ymm4  # A*p
        vaddpd  %ymm4, %ymm0, %ymm0  # acc0 += A*p
        vmulpd  %ymm5, %ymm3, %ymm3  # r[i]*A
        vmovupd (%rcx), %ymm4        # s[j..j+3]
        vaddpd  %ymm3, %ymm4, %ymm4  # s += r[i]*A
        vmovupd %ymm4, (%rcx)
        addq    $32, %rdx
        addq    $32, %r11
        addq    $32, %rcx
        subq    $4, %rax
        jmp     .Lcol4

        # -- scalar tail (0..3 elements) --
.Ltail:
        testq   %rax, %rax
        je      .Lhsum
.Ltail_loop:
        vmovsd  (%rdx), %xmm3        # A[i][j]
        vmovsd  (%r11), %xmm4        # p[j]
        vmulsd  %xmm3, %xmm4, %xmm4  # A*p
        vaddsd  %xmm4, %xmm2, %xmm2  # acc += A*p
        vmulsd  %xmm5, %xmm3, %xmm3  # r[i]*A
        vmovsd  (%rcx), %xmm7        # s[j]
        vaddsd  %xmm3, %xmm7, %xmm7  # s[j] += r[i]*A
        vmovsd  %xmm7, (%rcx)
        addq    $8, %rdx
        addq    $8, %r11
        addq    $8, %rcx
        decq    %rax
        jnz     .Ltail_loop

        # -- horizontal sum of vector accumulators + scalar tail --
.Lhsum:
        vextractf128 $1, %ymm0, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1
        vpermilpd $1, %xmm1, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)         # q[i] = result
        addq    $8, %r8
        addq    $8, %rbx             # next r element
        decq    %r13
        jnz     .Lrow

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   bicg, .-bicg
