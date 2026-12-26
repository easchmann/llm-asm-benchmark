# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# GNU assembler, AT&T syntax, System V ABI.

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
# Arguments on entry:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
# Register usage:
#   r11 = n rounded down to multiple of 4 (end of vector part)
#   r10 = column index j
#   ymm0 = dot-product accumulator / zero vector
#   ymm4 = zero vector for clearing y
#   ymm5 = broadcast tmp[i] (s)

        movq    %rsi, %r11
        andq    $-4, %r11               # r11 = n & ~3

        vxorpd  %xmm0, %xmm0, %xmm0     # zero
        vmovapd %ymm0, %ymm4            # ymm4 = four zero doubles

# ----------------------------------------------------------------
# Clear y: vector part (4 doubles at a time), then scalar tail.
# ----------------------------------------------------------------
        xorl    %r10d, %r10d
.Lclear_vec:
        cmpq    %r11, %r10
        jae     .Lclear_scalar
        vmovupd %ymm4, (%r8,%r10,8)
        addq    $4, %r10
        jmp     .Lclear_vec
.Lclear_scalar:
        cmpq    %rsi, %r10
        jae     .Lclear_done
        vmovsd  %xmm4, (%r8,%r10,8)
        incq    %r10
        jmp     .Lclear_scalar
.Lclear_done:

# ----------------------------------------------------------------
# Row loop: rdx = A + 8*n*i, r9 = &tmp[i], rdi counts rows.
# ----------------------------------------------------------------
.Lrow_loop:
        # --- tmp[i] = sum_j A[i][j] * x[j] ------------------------
        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0
        xorl    %r10d, %r10d
.Ldot_vec:
        cmpq    %r11, %r10
        jae     .Ldot_reduce
        vmovupd (%rdx,%r10,8), %ymm1
        vmulpd  (%rcx,%r10,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %r10
        jmp     .Ldot_vec
.Ldot_reduce:
        # reduce 4 lanes to 1: [s0+s2+s1+s3, ...]
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     # lanes: [s0+s2, s1+s3]
        vhaddpd %xmm0, %xmm0, %xmm0     # lanes: [s, s]
.Ldot_scalar:
        cmpq    %rsi, %r10
        jae     .Ldot_done
        vmovsd  (%rdx,%r10,8), %xmm1
        vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %r10
        jmp     .Ldot_scalar
.Ldot_done:
        vmovsd  %xmm0, (%r9)            # tmp[i] = s
        vbroadcastsd (%r9), %ymm5       # ymm5 = [s, s, s, s]

        # --- y[j] += A[i][j] * s ----------------------------------
        xorl    %r10d, %r10d
.Lay_vec:
        cmpq    %r11, %r10
        jae     .Lay_scalar
        vmulpd  (%rdx,%r10,8), %ymm5, %ymm1
        vaddpd  (%r8,%r10,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r8,%r10,8)
        addq    $4, %r10
        jmp     .Lay_vec
.Lay_scalar:
        cmpq    %rsi, %r10
        jae     .Lay_done
        vmovsd  (%rdx,%r10,8), %xmm1
        vmulsd  %xmm5, %xmm1, %xmm1     # low lane of ymm5 is s
        vaddsd  (%r8,%r10,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8,%r10,8)
        incq    %r10
        jmp     .Lay_scalar
.Lay_done:
        leaq    (%rdx,%rsi,8), %rdx     # advance to next row of A
        addq    $8, %r9                 # advance to next tmp element
        decq    %rdi
        jnz     .Lrow_loop

        vzeroupper
        ret
        .size   atax, .-atax
