# prefix_sum(long n, const long *a, long *out)
# System V AMD64: n = rdi, a = rsi, out = rdx
# Computes inclusive prefix sums of a into out.
# Uses AVX2: processes 4 elements (qwords) per iteration with an
# in-register Hillis-Steele scan, plus a running carry from previous blocks.
# Remainder (n % 4) elements handled scalar.

    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    mov     %rdi, %rcx              # rcx = remaining element count
    vpxor   %ymm3, %ymm3, %ymm3     # ymm3 = running vector (broadcast of carry), 0

    # ---- main loop: 4 elements per iteration ----
.Lloop4:
    cmp     $4, %rcx
    jb      .Ltail

    vmovdqu (%rsi), %ymm0          # ymm0 = a[i..i+3]
    vmovdqa %ymm0, %ymm2           # ymm2 = original block

    # step 1: pair up with offset 1 (out-of-range lanes fixed by blend)
    vpermq  $0x90, %ymm0, %ymm1    # ymm1 = lanes {0,0,1,2} of ymm0 (shift by 1)
    vpaddq  %ymm1, %ymm0, %ymm0
    vpblendd $0x3C, %ymm2, %ymm0, %ymm0   # keep orig lanes 0 (dwords 0,1)

    # step 2: pair up with offset 2
    vpermq  $0x40, %ymm0, %ymm1    # ymm1 = lanes {x,x,0,1} of ymm0 (shift by 2)
    vpaddq  %ymm1, %ymm0, %ymm0
    vpblendd $0xF0, %ymm2, %ymm0, %ymm0   # keep lanes 0,1 (dwords 0..3)

    # ymm0 now holds the in-block inclusive prefix sums;
    # add the carry broadcast from all previous blocks and store
    vpaddq  %ymm3, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)

    # carry for next block = broadcast of last lane
    vpermq  $0xFF, %ymm0, %ymm3

    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .Lloop4

    # ---- tail: 1..3 elements, scalar ----
.Ltail:
    vextracti128 $1, %ymm3, %xmm0
    vmovq   %xmm0, %rax             # rax = scalar running sum (0 if no blocks ran)
    test    %rcx, %rcx
    jz      .Ldone
.Ltail_loop:
    add     (%rsi), %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Ltail_loop
.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum
