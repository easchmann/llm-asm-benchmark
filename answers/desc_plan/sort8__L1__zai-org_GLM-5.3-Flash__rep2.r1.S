#
# sort8(long n, long *a)  --  x86-64 System V, GNU/AT&T syntax, AVX2 only.
#
# Sorts each group of 8 consecutive longs using an in-register bitonic
# sorting network.  Every group (64 bytes) lives in two YMM registers:
#   YMM0 = elements 0..3,  YMM1 = elements 4..7  (lane i = qword i)
#
# Network (all-inspectable, no 4-op register blends used):
#   stage 1 : CE(0,1)+ CE(2,3)- ; CE(4,5)- CE(6,7)+
#   stage 2 : CE(0,2)+ CE(1,3)+ ; CE(4,6)- CE(5,7)-
#   stage 3 : CE(0,1)+ CE(2,3)+ ; CE(4,5)- CE(6,7)-   (X asc run, Y desc run)
#   merge 1 : CE(i, i+4)+   cross-register, min -> YMM0
#   merge 2 : CE(0,2)+ CE(1,3)+ ; CE(4,6)+ CE(5,7)+
#   merge 3 : CE(0,1)+ CE(2,3)+ ; CE(4,5)+ CE(6,7)+   -> both regs ascending
#
# One intra-register compare-exchange stage:
#   T  = vpermq(V, swap-pairs-imm)      swapped-pair view of V
#   m  = vpcmpgtq(T, V)                 all-ones where V > T (per qword)
#   u  = (V ^ T) & m
#   mn = V ^ u                          per-pair minima (duplicated in pair)
#   mx = T ^ u                          per-pair maxima (duplicated in pair)
#   out = vpblendd imm(mx, mn)          place min/max per stage direction
#
# Cross-register CE (merge 1), all comparators ascending, min -> low reg:
#   m  = vpcmpgtq(V=T? no: (X > Y));   u = (X ^ Y) & m
#   Y' = Y ^ u = max ;  X' = X ^ u = min
#
# blend direction immediates (dst = imm ? mx : mn, per dword, qwords 0..3 = a pair):
#   pair asc : 0xCC   pair desc : 0x33
#   asc(0,1)/desc(2,3) : 0x3C      desc(0,1)/asc(2,3) : 0xC3
#   stride-2 asc : 0xF0            stride-2 desc : 0x0F

        .macro  STG src dst permm blendm
        vpermq    $\permm, %\src, %ymm2
        vpcmpgtq  %ymm2, %\src, %ymm5
        vpxor     %ymm2, %\src, %ymm3
        vpand     %ymm5, %ymm3, %ymm3
        vpxor     %ymm3, %\src, %ymm6
        vpxor     %ymm3, %ymm2, %ymm2
        vpblendd  $\blendm, %ymm2, %ymm6, %\dst
        .endm

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        # %rdi = n (positive multiple of 8), %rsi = a
        sarq    $3, %rdi                # group count G = n / 8

.Lgroup_loop:
        vmovdqu   (%rsi), %ymm0         # elements 0..3
        vmovdqu  32(%rsi), %ymm1        # elements 4..7

        # ---- bitonic 4-sort: X ascending, Y descending ----
        STG     %ymm0, %ymm0, 0xB1, 0x3C    # CE(0,1)+  CE(2,3)-
        STG     %ymm1, %ymm1, 0xB1, 0xC3    # CE(4,5)-  CE(6,7)+
        STG     %ymm0, %ymm0, 0x4E, 0xF0    # CE(0,2)+  CE(1,3)+
        STG     %ymm1, %ymm1, 0x4E, 0x0F    # CE(4,6)-  CE(5,7)-
        STG     %ymm0, %ymm0, 0xB1, 0xCC    # CE(0,1)+  CE(2,3)+   -> X sorted
        STG     %ymm1, %ymm1, 0xB1, 0x33    # CE(4,5)-  CE(6,7)-   -> Y sorted

        # ---- bitonic merge 1: CE(i, i+4) ascending, min -> YMM0 ----
        vpcmpgtq %ymm1, %ymm0, %ymm5       # m = X > Y
        vpxor    %ymm1, %ymm0, %ymm3       # t = X ^ Y
        vpand    %ymm5, %ymm3, %ymm3       # u = t & m
        vpxor    %ymm3, %ymm1, %ymm1       # Y' = Y ^ u = maxima
        vpxor    %ymm3, %ymm0, %ymm0       # X' = X ^ u = minima

        # ---- bitonic merge 2 and 3 (both halves ascending) ----
        STG     %ymm0, %ymm0, 0x4E, 0xF0    # CE(0,2)+  CE(1,3)+
        STG     %ymm1, %ymm1, 0x4E, 0xF0    # CE(4,6)+  CE(5,7)+
        STG     %ymm0, %ymm0, 0xB1, 0xCC    # CE(0,1)+  CE(2,3)+
        STG     %ymm1, %ymm1, 0xB1, 0xCC    # CE(4,5)+  CE(6,7)+

        # ---- store sorted group ----
        vmovdqu  %ymm0,   (%rsi)            # 4 smallest, ascending
        vmovdqu  %ymm1, 32(%rsi)            # 4 largest,  ascending
        addq     $64, %rsi
        decq     %rdi
        jne      .Lgroup_loop

        vzeroupper
        ret
        .size   sort8, .-sort8
