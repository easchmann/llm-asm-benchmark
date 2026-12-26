# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# A is n x m row-major: A[i*m + j]
# s[j] = sum_i A[i][j]*r[i]   (s is cleared first: it is undefined on entry)
# q[i] = sum_j A[i][j]*p[j]
# GNU assembler, AT&T syntax, System V ABI, AVX (256-bit, no AVX-512)

    .text
    .globl  bicg
    .type   bicg, @function
    .align  16
bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # r (7th argument) is on the stack at 8(%rsp) at entry
    movq        8(%rsp), %r10           # r10 = r

    # r11 = m & ~3  (limit for the 4-wide vector loop)
    movq        %rdi, %r11
    andq        $-4, %r11

    # ---- clear s (its initial contents are undefined) ----
    vxorpd      %ymm0, %ymm0, %ymm0
    xorl        %eax, %eax
.Lclear_vec:
    cmpq        %r11, %rax
    jae         .Lclear_tail
    vmovupd     %ymm0, (%rcx,%rax,8)    # s[j..j+3] = 0
    addq        $4, %rax
    jmp         .Lclear_vec
.Lclear_tail:
    cmpq        %rdi, %rax
    jae         .Lclear_done
    vmovsd      %xmm0, (%rcx,%rax,8)    # s[j] = 0
    incq        %rax
    jmp         .Lclear_tail
.Lclear_done:

    # ---- main loop over the n rows ----
.Lrow_loop:
    vxorpd      %ymm2, %ymm2, %ymm2     # ymm2 = dot-product accumulator (row * p)
    vmovddup    (%r10), %ymm3           # ymm3 = r[i] broadcast to all four lanes

    xorl        %eax, %eax              # rax = column index j
.Lvec_loop:
    cmpq        %r11, %rax
    jae         .Lvec_done
    vmovupd     (%rdx,%rax,8), %ymm0    # ymm0 = A[i][j..j+3]
    vmulpd      (%r9,%rax,8), %ymm0, %ymm1   # ymm1 = A * p[j..j+3]
    vaddpd      %ymm1, %ymm2, %ymm2     # q-accumulator += A * p
    vmulpd      %ymm3, %ymm0, %ymm5     # ymm5 = A * r[i]
    vaddpd      (%rcx,%rax,8), %ymm5, %ymm4  # ymm4 = s[j..j+3] + A * r[i]
    vmovupd     %ymm4, (%rcx,%rax,8)    # store s[j..j+3]
    addq        $4, %rax
    jmp         .Lvec_loop

.Lvec_done:
    # horizontal sum of ymm2 into xmm6 (q accumulator)
    vextractf128 $1, %ymm2, %xmm0
    vaddpd      %xmm0, %xmm2, %xmm6     # pairs of lanes summed
    vpermilpd   $1, %xmm6, %xmm1
    vaddsd      %xmm1, %xmm6, %xmm6     # xmm6 = scalar sum (row * p)

.Ltail_loop:
    cmpq        %rdi, %rax
    jae         .Lrow_end
    vmovsd      (%rdx,%rax,8), %xmm0    # xmm0 = A[i][j]
    vmulsd      (%r9,%rax,8), %xmm0, %xmm1   # A[i][j] * p[j]
    vaddsd      %xmm1, %xmm6, %xmm6     # sum += A[i][j] * p[j]
    vmulsd      %xmm3, %xmm0, %xmm5     # A[i][j] * r[i]
    vaddsd      (%rcx,%rax,8), %xmm5, %xmm4  # s[j] + A[i][j] * r[i]
    vmovsd      %xmm4, (%rcx,%rax,8)    # store s[j]
    incq        %rax
    jmp         .Ltail_loop

.Lrow_end:
    vmovsd      %xmm6, (%r8)            # q[i] = sum
    leaq        (%rdx,%rdi,8), %rdx     # advance A to the next row (8*m bytes)
    addq        $8, %r10                # advance r
    addq        $8, %r8                 # advance q
    decq        %rsi
    jne         .Lrow_loop

    vzeroupper
    ret

    .size   bicg, . - bicg

    .section .note.GNU-stack,"",@progbits
