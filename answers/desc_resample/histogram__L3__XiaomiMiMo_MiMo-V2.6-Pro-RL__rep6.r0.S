##  histogram(long n, const long *data, long nbins, long *hist)
##
##  System V AMD64 ABI:  rdi = n,  rsi = data,  rdx = nbins,  rcx = hist
##
##  data[] holds n 64-bit values, each in [0, nbins-1].
##  hist[] holds nbins 64-bit counters and is written completely (it is
##  output only):  hist[b] = number of data elements equal to b.
##
##  Implementation notes (no call is made and no AVX-512 is used):
##    nbins == 1    : the only bin is 0, so hist[0] = n.
##    nbins == 2,3,4: the counters live in AVX2 registers while data[] is
##                    scanned, so no memory traffic is produced except for the
##                    final few stores of the resulting counts.
##    otherwise     : hist[] is zeroed with "rep stosq" followed by a plain,
##                    unrolled  "hist[data[i]]++"  loop.
##
##  Only caller saved registers are used; the stack is not touched.

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        movq    %rcx, %r8              ## r8 = hist   (kept during the whole run)
        movq    %rdi, %r9              ## r9 = n

        ## ------------------- select the version -------------------
        cmpq    $4, %rdx
        jg      .Lscalar               ## nbins >= 5  -> generic version
        cmpq    $1, %rdx
        je      .Lone_bin              ## nbins == 1
        cmpq    $2, %rdx
        je      .Lsimd2                ## nbins == 2
        cmpq    $3, %rdx
        je      .Lsimd3                ## nbins == 3
        jmp     .Lsimd4                ## nbins == 4

        .p2align 4
## nbins == 1: every data element is 0, thus hist[0] = n
.Lone_bin:
        movq    %r9, (%r8)
        ret

        .p2align 4
## ----------------------- generic scalar version -----------------------
.Lscalar:
        ## ---- hist[] = 0 for all nbins entries (stosq destroys rdi/rcx) ----
        movq    %r8, %rdi              ## rdi = hist      (stosq destination)
        movq    %rdx, %rcx             ## rcx = nbins     (stosq count)
        xorl    %eax, %eax             ## rax = 0         (stosq value)
        cld                            ## forward direction
        rep     stosq

        movq    %r9, %rdi
        andq    $7, %rdi               ## rdi = n % 8  (tail elements)
        movq    %r9, %rcx
        shrq    $3, %rcx               ## rcx = n / 8  (loop iterations)
        jz      .Lscalar_tail
        .p2align 4
.Lscalar_loop:                          ## 8 elements per iteration
        movq     0(%rsi), %rax
        movq     8(%rsi), %rdx
        movq    16(%rsi), %r9
        movq    24(%rsi), %r10
        incq    (%r8,%rax,8)
        incq    (%r8,%rdx,8)
        incq    (%r8,%r9,8)
        incq    (%r8,%r10,8)
        movq    32(%rsi), %rax
        movq    40(%rsi), %rdx
        movq    48(%rsi), %r9
        movq    56(%rsi), %r10
        incq    (%r8,%rax,8)
        incq    (%r8,%rdx,8)
        incq    (%r8,%r9,8)
        incq    (%r8,%r10,8)
        addq    $64, %rsi
        decq    %rcx
        jnz     .Lscalar_loop

.Lscalar_tail:                          ## the remaining n%8 elements
        testq   %rdi, %rdi
        jz      .Lscalar_done
.Lscalar_tail_loop:
        movq    (%rsi), %rax
        incq    (%r8,%rax,8)
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lscalar_tail_loop
.Lscalar_done:
        ret

        .p2align 4
## ------------------- AVX2 version, nbins == 2 -------------------
##  Each accumulator is 4 lanes; one lane per element of a 4 element chunk
##  (lane counters are summed when the data is finished).
.Lsimd2:
        vpxor          %ymm2, %ymm2, %ymm2      ## constant 0
        vpbroadcastq   .Lbin1(%rip), %ymm3      ## constant 1
        vpxor          %ymm6, %ymm6, %ymm6      ## bin 0 counter
        vpxor          %ymm7, %ymm7, %ymm7      ## bin 1 counter
        movq           %r9, %rcx
        shrq           $2, %rcx                 ## 4 data elements per turn
        jz             .Lflush2
        .p2align 4
.Lsimd2_loop:
        vmovdqu        (%rsi), %ymm0            ## 4 data values
        vpcmpeqq       %ymm2, %ymm0, %ymm1      ## lanes equal to 0
        vpsubq         %ymm1, %ymm6, %ymm6      ## acc += (lane == 0)
        vpcmpeqq       %ymm3, %ymm0, %ymm1      ## lanes equal to 1
        vpsubq         %ymm1, %ymm7, %ymm7      ## acc += (lane == 1)
        addq           $32, %rsi
        decq           %rcx
        jnz            .Lsimd2_loop
.Lflush2:
        ## hist[0] = sum of the ymm6 lanes
        vextracti128   $1, %ymm6, %xmm10
        vpaddq         %xmm10, %xmm6, %xmm6
        vpshufd        $0x4e, %xmm6, %xmm10
        vpaddq         %xmm10, %xmm6, %xmm6
        vmovq          %xmm6, %rax
        movq           %rax, 0(%r8)
        ## hist[1] = sum of the ymm7 lanes
        vextracti128   $1, %ymm7, %xmm10
        vpaddq         %xmm10, %xmm7, %xmm7
        vpshufd        $0x4e, %xmm7, %xmm10
        vpaddq         %xmm10, %xmm7, %xmm7
        vmovq          %xmm7, %rax
        movq           %rax, 8(%r8)
        jmp            .Ltail_rem

        .p2align 4
## ------------------- AVX2 version, nbins == 3 -------------------
.Lsimd3:
        vpxor          %ymm2, %ymm2, %ymm2      ## constant 0
        vpbroadcastq   .Lbin1(%rip), %ymm3      ## constant 1
        vpbroadcastq   .Lbin2(%rip), %ymm4      ## constant 2
        vpxor          %ymm6, %ymm6, %ymm6      ## bin 0 counter
        vpxor          %ymm7, %ymm7, %ymm7      ## bin 1 counter
        vpxor          %ymm8, %ymm8, %ymm8      ## bin 2 counter
        movq           %r9, %rcx
        shrq           $2, %rcx
        jz             .Lflush3
        .p2align 4
.Lsimd3_loop:
        vmovdqu        (%rsi), %ymm0            ## 4 data values
        vpcmpeqq       %ymm2, %ymm0, %ymm1
        vpsubq         %ymm1, %ymm6, %ymm6      ## acc0 += (lane == 0)
        vpcmpeqq       %ymm3, %ymm0, %ymm1
        vpsubq         %ymm1, %ymm7, %ymm7      ## acc1 += (lane == 1)
        vpcmpeqq       %ymm4, %ymm0, %ymm1
        vpsubq         %ymm1, %ymm8, %ymm8      ## acc2 += (lane == 2)
        addq           $32, %rsi
        decq           %rcx
        jnz            .Lsimd3_loop
.Lflush3:
        vextracti128   $1, %ymm6, %xmm10
        vpaddq         %xmm10, %xmm6, %xmm6
        vpshufd        $0x4e, %xmm6, %xmm10
        vpaddq         %xmm10, %xmm6, %xmm6
        vmovq          %xmm6, %rax
        movq           %rax, 0(%r8)

        vextracti128   $1, %ymm7, %xmm10
        vpaddq         %xmm10, %xmm7, %xmm7
        vpshufd        $0x4e, %xmm7, %xmm10
        vpaddq         %xmm10, %xmm7, %xmm7
        vmovq          %xmm7, %rax
        movq           %rax, 8(%r8)

        vextracti128   $1, %ymm8, %xmm10
        vpaddq         %xmm10, %ymm8, %xmm8
        vpshufd        $0x4e, %xmm8, %xmm10
        vpaddq         %xmm10, %xmm8, %xmm8
        vmovq          %xmm8, %rax
        movq           %rax, 16(%r8)
        jmp            .Ltail_rem

        .p2align 4
## ------------------- AVX2 version, nbins == 4 -------------------
.Lsimd4:
        vpxor          %ymm2, %ymm2, %ymm2      ## constant 0
        vpbroadcastq   .Lbin1(%rip), %ymm3      ## constant 1
        vpbroadcastq   .Lbin2(%rip), %ymm4      ## constant 2
        vpbroadcastq   .Lbin3(%rip), %ymm5      ## constant 3
        vpxor          %ymm6, %ymm6, %ymm6      ## bin 0 counter
        vpxor          %ymm7, %ymm7, %ymm7      ## bin 1 counter
        vpxor          %ymm8, %ymm8, %ymm8      ## bin 2 counter
        vpxor          %ymm9, %ymm9, %ymm9      ## bin 3 counter
        movq           %r9, %rcx
        shrq           $2, %rcx
        jz             .Lflush4
        .p2align 4
.Lsimd4_loop:
        vmovdqu        (%rsi), %ymm0            ## 4 data values
        vpcmpeqq       %ymm2, %ymm0, %ymm1
        vpsubq         %ymm1, %ymm6, %ymm6      ## acc0 += (lane == 0)
        vpcmpeqq       %ymm3, %ymm0, %ymm1
        vpsubq         %ymm1, %ymm7, %ymm7      ## acc1 += (lane == 1)
        vpcmpeqq       %ymm4, %ymm0, %ymm1
        vpsubq         %ymm1, %ymm8, %ymm8      ## acc2 += (lane == 2)
        vpcmpeqq       %ymm5, %ymm0, %ymm1
        vpsubq         %ymm1, %ymm9, %ymm9      ## acc3 += (lane == 3)
        addq           $32, %rsi
        decq           %rcx
        jnz            .Lsimd4_loop
.Lflush4:
        vextracti128   $1, %ymm6, %xmm10
        vpaddq         %xmm10, %xmm6, %xmm6
        vpshufd        $0x4e, %xmm6, %xmm10
        vpaddq         %xmm10, %xmm6, %xmm6
        vmovq          %xmm6, %rax
        movq           %rax, 0(%r8)

        vextracti128   $1, %ymm7, %xmm10
        vpaddq         %xmm10, %xmm7, %xmm7
        vpshufd        $0x4e, %xmm7, %xmm10
        vpaddq         %xmm10, %xmm7, %xmm7
        vmovq          %xmm7, %rax
        movq           %rax, 8(%r8)

        vextracti128   $1, %ymm8, %xmm10
        vpaddq         %xmm10, %xmm8, %xmm8
        vpshufd        $0x4e, %xmm8, %xmm10
        vpaddq         %xmm10, %xmm8, %xmm8
        vmovq          %xmm8, %rax
        movq           %rax, 16(%r8)

        vextracti128   $1, %ymm9, %xmm10
        vpaddq         %xmm10, %xmm9, %xmm9
        vpshufd        $0x4e, %xmm9, %xmm10
        vpaddq         %xmm10, %xmm9, %xmm9
        vmovq          %xmm9, %rax
        movq           %rax, 24(%r8)
        jmp            .Ltail_rem

        .p2align 4
## leftover n%4 elements after the AVX2 loop (shared by all AVX2 paths)
.Ltail_rem:
        movq           %r9, %rcx
        andq           $3, %rcx                 ## n % 4 elements
        jz             .Ldone_avx
.Ltail_rem_loop:
        movq           (%rsi), %rax
        incq           (%r8,%rax,8)
        addq           $8, %rsi
        decq           %rcx
        jnz            .Ltail_rem_loop
.Ldone_avx:
        vzeroupper
        ret

        .size   histogram, .-histogram

        .section .rodata
        .p2align 3
.Lbin1: .quad   1
.Lbin2: .quad   2
.Lbin3: .quad   3

        .section .note.GNU-stack,"",@progbits
