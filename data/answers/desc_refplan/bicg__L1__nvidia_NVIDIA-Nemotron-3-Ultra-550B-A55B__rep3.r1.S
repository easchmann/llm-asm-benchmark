.section .text
.globl bicg
.type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
bicg:
    # Load 7th argument (r) from stack
    movq    8(%rsp), %r10          # r10 = r

    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r
    # Compute vector loop bound: r11 = m & -4
    movq    %rdi, %r11
    andq    $-4, %r11

    # ------------------------------------------------------------------
    # 1. Clear s (size m) to zero
    # ------------------------------------------------------------------
    vxorps  %ymm0, %ymm0, %ymm0     # ymm0 = 0
    xorq    %rax, %rax              # j = 0
.Lclear_vec:
    cmpq    %r11, %rax
    jge     .Lclear_scalar
    vmovupd %ymm0, (%rcx,%rax,8)    # store 4 zeros to s[j]
    addq    $4, %rax
    jmp     .Lclear_vec
.Lclear_scalar:
    cmpq    %rdi, %rax
    jge     .Lclear_done
    vmovq   %xmm0, (%rcx,%rax,8)    # store 1 zero
    incq    %rax
    jmp     .Lclear_scalar
.Lclear_done:

    # ------------------------------------------------------------------
    # 2. Outer loop over rows (n rows)
    # ------------------------------------------------------------------
    # rsi = n (row counter), rdx = current row pointer (A), r8 = q, r10 = r
    testq   %rsi, %rsi
    jle     .Lend

.Lrow_loop:
    # Initialize dot product accumulator
    vxorps  %ymm2, %ymm2, %ymm2     # ymm2 = 0 (sum of A[i][j]*p[j])
    # Broadcast r[i] into ymm3
    vbroadcastsd (%r10), %ymm3      # ymm3 = r[i] replicated

    xorq    %rax, %rax              # j = 0

    # ---- Vector inner loop (j < r11, step 4) ----
.Lvec_loop:
    cmpq    %r11, %rax
    jge     .Lscalar_loop

    # Load A[i][j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4    # ymm4 = A row elements
    # Load p[j..j+3]
    vmovupd (%r9,%rax,8), %ymm5     # ymm5 = p elements
    # ymm5 = A * p
    vmulpd  %ymm4, %ymm5, %ymm5
    # ymm2 += A * p
    vaddpd  %ymm5, %ymm2, %ymm2

    # ymm5 = A * r[i]  (ymm3 is broadcast r[i])
    vmulpd  %ymm4, %ymm3, %ymm5
    # Load s[j..j+3]
    vmovupd (%rcx,%rax,8), %ymm4    # ymm4 = s elements
    # ymm4 += A * r[i]
    vaddpd  %ymm5, %ymm4, %ymm4
    # Store back to s
    vmovupd %ymm4, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lvec_loop

    # ---- Scalar tail loop (j from r11 to m-1) ----
.Lscalar_loop:
    cmpq    %rdi, %rax
    jge     .Lreduce

    # Load A[i][j]
    vmovsd  (%rdx,%rax,8), %xmm4    # xmm4 = A[i][j]
    # Load p[j]
    vmovsd  (%r9,%rax,8), %xmm5     # xmm5 = p[j]
    # Multiply
    vmulsd  %xmm4, %xmm5, %xmm5
    # Accumulate into low element of ymm2 using legacy SSE to avoid zeroing upper 128 bits
    addsd   %xmm5, %xmm2

    # s[j] += r[i] * A[i][j]
    vmulsd  %xmm3, %xmm4, %xmm5     # xmm5 = r[i] * A[i][j]
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lscalar_loop

    # ---- Reduce ymm2 to scalar and store to q[i] ----
.Lreduce:
    # Horizontal add of ymm2 (4 doubles)
    vextractf128 $1, %ymm2, %xmm4   # xmm4 = upper 128 bits
    vaddpd  %xmm4, %xmm2, %xmm2     # add upper to lower
    vhaddpd %xmm2, %xmm2, %xmm2     # hadd within 128-bit
    vmovsd  %xmm2, (%r8)            # store q[i]

    # Advance to next row
    leaq    (%rdx,%rdi,8), %rdx     # rdx += m*8 (next row)
    addq    $8, %r10                # r += 1
    addq    $8, %r8                 # q += 1
    decq    %rsi                    # n--
    jne     .Lrow_loop

.Lend:
    vzeroupper
    ret

.size bicg, .-bicg
