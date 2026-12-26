#include <immintrin.h>

#define VLEN 32
#define NLANES (VLEN / 8)       // 4

.text
.align 16
.globl popcount
.type popcount, @function
popcount:
    # rdi = n
    # rsi = a (const unsigned long *)
    # rdx = counts (long *)

    testq   %rdi, %rdi
    jle     .Ldone

    # Vector constants
    vpcmpeqb %ymm0, %ymm0, %ymm0          # all-ones
    vpsrlq   $4, %ymm0, %ymm1             # 0x0F0F0F0F0F0F0F0F
    vmovdqa  %ymm1, %ymm12                # keep mask in ymm12
    vpxor    %ymm13, %ymm13, %ymm13       # zero
    vmovdqa  .Lcnt4(%rip), %ymm14         # 4-bit popcount LUT

    xorl    %ecx, %ecx                    # i = 0
    testq   %rdi, %rdi
    jle     .Ltail

.Lvec_loop:
    cmpq    $NLANES, %rdi
    jl      .Ltail

    vmovdqu (%rsi,%rcx,8), %ymm0          # load 4 x uint64
    vmovdqa %ymm0, %ymm1

    # low nibbles
    vpand   %ymm12, %ymm0, %ymm0
    vpshufb %ymm14, %ymm0, %ymm0
    # high nibbles
    vpsrlq  $4, %ymm1, %ymm1
    vpand   %ymm12, %ymm1, %ymm1
    vpshufb %ymm14, %ymm1, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0           # byte popcounts

    # Horizontal reduction to 64-bit lanes
    vpsadbw %ymm13, %ymm0, %ymm0          # 2 x 64-bit sums per 128-bit lane
    vpermq  $0xEE, %ymm0, %ymm1           # swap 64-bit halves in each lane
    vpaddq  %ymm1, %ymm0, %ymm0           # 4 x 64-bit popcounts

    vmovdqu %ymm0, (%rdx,%rcx,8)          # store 4 x long
    addq    $NLANES, %rcx
    subq    $NLANES, %rdi
    jg      .Lvec_loop

.Ltail:
    testq   %rdi, %rdi
    jz      .Ldone

    # Scalar tail
.Lscalar_loop:
    movq    (%rsi,%rcx,8), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.align 16
.Lcnt4:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

.size popcount, .-popcount
