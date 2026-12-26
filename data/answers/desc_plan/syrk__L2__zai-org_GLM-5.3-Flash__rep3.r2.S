# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes C = alpha*A*A^T + beta*C on the lower triangle (j <= i) of C,
# including the diagonal.  C is n x n, A is n x m, both row-major.
#
# GNU assembler, AT&T syntax, x86-64 System V Linux.  AVX (no AVX-512, no FMA).
#
# The dot product over k is vectorized (4 doubles per accumulator, two
# accumulators, 8 doubles per iteration), the j dimension is handled exactly
# by the loop count, so only one remainder problem exists (m % 8), handled
# by a scalar tail of up to 7 iterations.
#
# NOTE: the scalar tail accumulates into a separate scratch XMM register.
# Accumulating into xmm2 (the low half of accumulator ymm2) would zero the
# upper 128 bits of ymm2, because VEX-encoded 128-bit ops clear the upper
# YMM bits of their destination -- losing two of the four vector partial
# sums before the horizontal reduction.

        .text
        .globl syrk
        .type syrk, @function
syrk:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

# Argument map on entry:  rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
#                         rdx = C, rcx = A
        vbroadcastsd %xmm0, %ymm0        # ymm0 = alpha (lane 0 keeps scalar)
        vbroadcastsd %xmm1, %ymm1        # ymm1 = beta  (lane 0 keeps scalar)

        mov     %rcx, %r10               # r10 = original A base pointer
        mov     %rdi, %rbx               # rbx = outer loop countdown = n
        mov     %rsi, %r9
        and     $-8, %r9                 # r9 = m & ~7 (count for 8-wide loop;
                                         #  the scalar tail covers 0..7 more)
        xor     %r11, %r11               # r11 = i (outer loop index)

# ------------------------------- outer loop over i -----------------------
.Louter:
        mov     %r10, %r13               # r13 = A row-j base, restarts at A
        mov     %rdx, %r12               # r12 = C element pointer, C[i,0]
        lea     1(%r11), %r15            # r15 = inner countdown = i+1 (j=0..i)

# ------------------------------- inner loop over j -----------------------
.Ljloop:
        mov     %rcx, %rax               # rax = running ptr into A row i
        mov     %r13, %r14               # r14 = running ptr into A row j
        vxorpd  %ymm2, %ymm2, %ymm2      # accumulator 1
        vxorpd  %ymm3, %ymm3, %ymm3      # accumulator 2
        xor     %r8, %r8                 # k counter (in doubles)

# vector k loop: 8 doubles (2 x 4-wide) per iteration; only runs while a
# full 8-element block lies inside the k range (r9 = m & ~7)
.Lkvec:
        cmp     %r9, %r8
        jae     .Lktail
        vmovupd (%rax), %ymm4
        vmovupd (%r14), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd 32(%rax), %ymm4
        vmovupd 32(%r14), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        add     $64, %rax
        add     $64, %r14
        add     $8, %r8
        jmp     .Lkvec

# scalar k tail: 0..7 remaining doubles, accumulated into xmm5 (NOT into
# the low half of ymm2, which would clobber its upper lanes)
.Lktail:
        vxorpd  %xmm5, %xmm5, %xmm5      # tail accumulator
.Lktail_loop:
        cmp     %rsi, %r8
        jae     .Lreduce
        vmovsd  (%rax), %xmm4
        vmulsd  (%r14), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm5, %xmm5
        add     $8, %rax
        add     $8, %r14
        inc     %r8
        jmp     .Lktail_loop

# horizontal reduction of ymm2+ymm3 into xmm2 lane 0, then add tail sum
.Lreduce:
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2      # lane 0 = sum of all 8 lanes
        vaddsd  %xmm5, %xmm2, %xmm2      # add the scalar tail part

# C[i,j] = alpha*dot + beta*C[i,j]; store back
        vmovsd  (%r12), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5      # beta * C[i,j]
        vmulsd  %xmm2, %xmm0, %xmm4      # alpha * dot
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r12)

        add     $8, %r12                 # next C element of row i
        lea     (%r13,%rsi,8), %r13      # A row-j base += m*8 bytes
        dec     %r15
        jnz     .Ljloop

# advance row bases: C row stride is n doubles, A row stride is m doubles
        lea     (%rdx,%rdi,8), %rdx
        lea     (%rcx,%rsi,8), %rcx
        inc     %r11                     # i++
        dec     %rbx
        jnz     .Louter

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size syrk, .-syrk
