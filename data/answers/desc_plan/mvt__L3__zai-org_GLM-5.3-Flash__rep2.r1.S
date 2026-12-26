## ---------------------------------------------------------------------------
## mvt:  x1[i] += sum_j A[i][j]*y_1[j]
##       x2[i] += sum_j A[j][i]*y_2[j]
##
## void mvt(long n, double *x1, double *x2, const double *y_1,
##          const double *y_2, const double *A)
##
## System V AMD64 arguments:
##   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
##
## AVX / FMA (128- and 256-bit), no AVX-512, no external calls.
## All vector memory operands are unaligned-capable (movupd/movsd).
## Broadcasting a single scalar uses vbroadcastsd (m64 -> all lanes);
## vmovddup with a ymm destination would duplicate PAIRS from 32 bytes
## and is not usable here.
## ---------------------------------------------------------------------------
        .text
        .globl  mvt
mvt:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r14              # r14 = n * 8  (row stride of A, bytes)
        shl     $3, %r14
        mov     %rdi, %r12              # r12 = phase-1 row countdown (n rows)

## ------------------------------------------------------------------
## Phase 1:  x1[i] += dot(A row i, y_1)
##   rbx walks the row bases of A (+= r14 per row)
##   r15 walks the row elements, r13 walks y_1, rax = remaining count
##   two YMM accumulators (2-way unroll) + scalar tail accumulator
## ------------------------------------------------------------------
        mov     %r9, %rbx               # rbx = A base address

.Lp1_row:
        mov     %rdi, %rax              # per-row element count = n
        mov     %rcx, %r13              # r13 = y_1
        mov     %rbx, %r15              # r15 = current A row
        vxorpd  %ymm0, %ymm0, %ymm0    # accumulators, fresh each row
        vxorpd  %ymm1, %ymm1, %ymm1

        cmp     $8, %rax
        jb      .Lp1_vec1

.Lp1_vec2:
        vmovupd (%r15), %ymm2
        vmovupd (%r13), %ymm3
        vmovupd 32(%r15), %ymm4
        vmovupd 32(%r13), %ymm5
        vfmadd231pd %ymm3, %ymm2, %ymm0  # ymm0 += ymm2 * ymm3
        vfmadd231pd %ymm5, %ymm4, %ymm1  # ymm1 += ymm4 * ymm5
        add     $64, %r15
        add     $64, %r13
        sub     $8, %rax
        cmp     $8, %rax
        jae     .Lp1_vec2

.Lp1_vec1:
        cmp     $4, %rax
        jb      .Lp1_tail
.Lp1_v1loop:
        vmovupd (%r15), %ymm2
        vmovupd (%r13), %ymm3
        vfmadd231pd %ymm3, %ymm2, %ymm0
        add     $32, %r15
        add     $32, %r13
        sub     $4, %rax
        cmp     $4, %rax
        jae     .Lp1_v1loop

.Lp1_tail:
        vxorpd  %xmm2, %xmm2, %xmm2    # scalar-tail accumulator (0..3 elems)
        test    %rax, %rax
        jz      .Lp1_hsum
.Lp1_tloop:
        vmovsd  (%r15), %xmm3
        vmovsd  (%r13), %xmm4
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        add     $8, %r15
        add     $8, %r13
        sub     $1, %rax
        jnz     .Lp1_tloop

.Lp1_hsum:
        vaddpd  %ymm1, %ymm0, %ymm0    # merge the two unrolled accumulators
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm0, %xmm5, %xmm5    # low pair: d0+d2, high pair: d1+d3
        vhaddpd %xmm5, %xmm5, %xmm5    # both lanes = total dot product
        vaddsd  %xmm2, %xmm5, %xmm5    # add scalar-tail partial sum
        vaddsd  (%rsi), %xmm5, %xmm5   # add incoming x1[i]
        vmovsd  %xmm5, (%rsi)
        add     $8, %rsi               # next x1 element
        add     %r14, %rbx             # next A row
        sub     $1, %r12
        jnz     .Lp1_row

## ------------------------------------------------------------------
## Phase 2:  x2[i] += sum_j A[j][i]*y_2[j]
##   Process x2 in contiguous blocks: full blocks of 16 doubles
##   (four YMM accumulators), blocks of 4 doubles, then a scalar tail.
##   For each j, a contiguous piece of row j of A is streamed and
##   y_2[j] is broadcast (vbroadcastsd ymm, m64); r10 = byte offset of
##   the current block within the row (= byte offset within x2 as well).
## ------------------------------------------------------------------
        xor     %r10d, %r10d           # r10 = block byte offset, starts at 0
        mov     %rdi, %r11
        and     $15, %r11              # r11 = n mod 16 (remainder count)
        mov     %rdi, %rax
        shr     $4, %rax               # rax = number of full 16-double blocks

        test    %rax, %rax
        jz      .Lp2_rem4start

## ----- full 16-double blocks (4 x YMM accumulators) -----
.Lp2_full_outer:
        mov     %r9, %rbx              # rbx = A base, advances by r14 per j
        mov     %r8, %r13              # r13 = y_2
        lea     (%rdx,%r10,1), %r15
        vmovupd (%r15), %ymm0          # seed accumulators with x2 values
        vmovupd 32(%r15), %ymm1
        vmovupd 64(%r15), %ymm2
        vmovupd 96(%r15), %ymm3
        mov     %rdi, %r12             # r12 = j countdown = n
.Lp2_full_inner:
        vbroadcastsd (%r13), %ymm4     # broadcast y_2[j] to all four lanes
        vfmadd231pd (%rbx,%r10,1), %ymm4, %ymm0
        vfmadd231pd 32(%rbx,%r10,1), %ymm4, %ymm1
        vfmadd231pd 64(%rbx,%r10,1), %ymm4, %ymm2
        vfmadd231pd 96(%rbx,%r10,1), %ymm4, %ymm3
        add     %r14, %rbx             # next row of A
        add     $8, %r13               # next y_2 element
        sub     $1, %r12
        jnz     .Lp2_full_inner
        lea     (%rdx,%r10,1), %r15
        vmovupd %ymm0, (%r15)
        vmovupd %ymm1, 32(%r15)
        vmovupd %ymm2, 64(%r15)
        vmovupd %ymm3, 96(%r15)
        add     $128, %r10             # next block base
        sub     $1, %rax
        jnz     .Lp2_full_outer

## ----- remainder: blocks of 4 doubles -----
.Lp2_rem4start:
        cmp     $4, %r11
        jb      .Lp2_scalar_start
.Lp2_rem4:
        mov     %r9, %rbx
        mov     %r8, %r13
        lea     (%rdx,%r10,1), %r15
        vmovupd (%r15), %ymm0          # seed accumulator with x2 values
        mov     %rdi, %r12
.Lp2_r4inner:
        vbroadcastsd (%r13), %ymm4     # broadcast y_2[j] to all four lanes
        vfmadd231pd (%rbx,%r10,1), %ymm4, %ymm0
        add     %r14, %rbx
        add     $8, %r13
        sub     $1, %r12
        jnz     .Lp2_r4inner
        lea     (%rdx,%r10,1), %r15
        vmovupd %ymm0, (%r15)
        add     $32, %r10
        sub     $4, %r11
        cmp     $4, %r11
        jae     .Lp2_rem4

## ----- scalar tail: 0..3 individual x2 elements -----
.Lp2_scalar_start:
        test    %r11, %r11
        jz      .Ldone
.Lp2_rem1:
        mov     %r9, %rbx
        mov     %r8, %r13
        lea     (%rdx,%r10,1), %r15
        vmovsd  (%r15), %xmm0          # seed with x2[i] (initial value)
        mov     %rdi, %r12
.Lp2_r1inner:
        vmovsd  (%rbx,%r10,1), %xmm1   # A[j][i], stride = r14 per j
        vmulsd  (%r13), %xmm1, %xmm1   # * y_2[j]
        vaddsd  %xmm1, %xmm0, %xmm0
        add     %r14, %rbx
        add     $8, %r13
        sub     $1, %r12
        jnz     .Lp2_r1inner
        lea     (%rdx,%r10,1), %r15
        vmovsd  %xmm0, (%r15)          # store updated x2[i]
        add     $8, %r10
        sub     $1, %r11
        jnz     .Lp2_rem1

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
