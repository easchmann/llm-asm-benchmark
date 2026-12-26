# void popcount(long n, const unsigned long *a, long *counts)
# Counts the number of set bits in each 64-bit element of a[]
# and stores the result in counts[].
#
# Uses AVX2: nibble-lookup via vpshufb + vpsadbw for per-qword
# horizontal sums. Tail (1..3 elements) handled one qword at a
# time with the same SIMD sequence.

    .text
    .globl popcount

# POPCNT4: compute popcount of four packed qwords.
#  %1: ymm holding 4 qwords in, also receives 4 popcounts (one per 64-bit lane)
#
#  For every byte of input: b = (b & 0x0f) + popcnt_lookup[b >> 4]
#  Then vpsadbw sums 8 bytes -> each original 64-bit word.
    .macro POPCNT4 ymm_data
    vmovdqa  popmask(%rip),  %ymm1          # 0x0f per byte
    vpand    %ymm1, \ymm_data, %ymm2        # low nibbles
    vpsrlw   $4, \ymm_data, %ymm3           # high nibbles shifted down
    vpand    %ymm1, %ymm3, %ymm3
    vmovdqa  poptab(%rip),  %ymm1
    vpshufb  %ymm2, %ymm1, %ymm2            # popcount of low nibbles
    vpshufb  %ymm3, %ymm1, %ymm3            # popcount of high nibbles
    vpaddb   %ymm3, %ymm2, \ymm_data        # popcount per byte
    vpxor    %ymm1, %ymm1, %ymm1
    vpsadbw  %ymm1, \ymm_data, \ymm_data    # sum 8 bytes -> per-qword counts
    .endm

popcount:
    xor     %rcx, %rcx                      # i = 0

.Lloop:                                     # main loop: 4 qwords per iteration
    lea     4(%rcx), %r8
    cmp     %r8, %rdi
    jb      .Ltail                          # n - i < 4 -> tail
    vmovdqu (%rsi,%rcx,8), %ymm0
    POPCNT4 %ymm0
    vmovdqu %ymm0, (%rdx,%rcx,8)
    add     $4, %rcx
    jmp     .Lloop

.Ltail:                                     # 1..3 remaining elements
    cmp     %rdi, %rcx
    jae     .Ldone
    vmovq   (%rsi,%rcx,8), %xmm0            # load one qword
    vpbroadcastq %xmm0, %ymm0
    POPCNT4 %ymm0
    vextractf128 $0, %ymm0, %xmm0           # result for this qword in lane 0
    vmovq   %xmm0, (%rdx,%rcx,8)
    inc     %rcx
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align  32
popmask:
    .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

poptab:                                     # popcount of nibbles 0..15
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
