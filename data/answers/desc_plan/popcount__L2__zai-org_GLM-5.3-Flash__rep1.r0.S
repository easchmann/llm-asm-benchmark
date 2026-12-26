## void popcount(long n, const unsigned long *a, long *counts)
## counts_i = popcount64(a_i), for 0 <= i < n.
## GNU assembler, AT&T syntax, System V AMD64.
## Main loop: AVX2, 4 elements (256 bits) per iteration, SWAR popcount per
## 64-bit lane, finished with vpsadbw. Tail: scalar 64-bit SWAR for the
## remaining n mod 4 elements. No calls, no stack frame, no AVX-512.

    .text
    .globl popcount
    .type  popcount, @function
    .align 16
popcount:
    ## Inputs: rdi = n, rsi = a, rdx = counts.
    ## ymm1..ymm3: SWAR masks, ymm4: zero, ymm0/ymm5/ymm6: working data.
    vpxor   %ymm4, %ymm4, %ymm4
    vmovdqa .Lm1(%rip), %ymm1
    vmovdqa .Lm2(%rip), %ymm2
    vmovdqa .Lm4(%rip), %ymm3

    cmp     $4, %rdi
    jb      .Ltail_prep

    .align 16
.Lmain_loop:
    vmovdqu (%rsi), %ymm0

    ## Step A: x = x - ((x >> 1) & m1)
    vpsrlq  $1, %ymm0, %ymm5
    vpand   %ymm1, %ymm5, %ymm5
    vpsubq  %ymm5, %ymm0, %ymm0

    ## Step B: x = (x & m2) + ((x >> 2) & m2)
    vpsrlq  $2, %ymm0, %ymm5
    vpand   %ymm2, %ymm5, %ymm5
    vpand   %ymm2, %ymm0, %ymm6
    vpaddq  %ymm5, %ymm6, %ymm0

    ## Step C: x = (x + (x >> 4)) & m4  -- each byte now holds its byte popcount
    vpsrlq  $4, %ymm0, %ymm5
    vpaddq  %ymm5, %ymm0, %ymm0
    vpand   %ymm3, %ymm0, %ymm0

    ## Step D: per-64-bit-lane byte sums. vpsadbw works in two independent
    ## 128-bit lanes with two disjoint 8-byte groups per lane, which coincide
    ## exactly with the four 64-bit elements; group sums fit in 16 bits.
    vpsadbw %ymm4, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    cmp     $4, %rdi
    jae     .Lmain_loop

.Ltail_prep:
    test    %rdi, %rdi
    jz      .Ldone
    movabs  $0x5555555555555555, %r8
    movabs  $0x3333333333333333, %r9
    movabs  $0x0f0f0f0f0f0f0f0f, %r10
    movabs  $0x0101010101010101, %r11

    .align 16
.Ltail_loop:
    ## Same SWAR formula in scalar form; the finisher is multiply+shift:
    ## (x * 0x0101010101010101) >> 56 == popcount(x)
    mov     (%rsi), %rax

    mov     %rax, %rcx
    shr     $1, %rcx
    and     %r8, %rcx
    sub     %rcx, %rax

    mov     %rax, %rcx
    and     %r9, %rax
    shr     $2, %rcx
    and     %r9, %rcx
    add     %rcx, %rax

    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax
    and     %r10, %rax

    imul    %r11, %rax
    shr     $56, %rax

    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    sub     $1, %rdi
    jne     .Ltail_loop

.Ldone:
    ret

    .size popcount, .-popcount

    .section .rodata
    .align 32
.Lm1:   .quad 0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
.Lm2:   .quad 0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
.Lm4:   .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
