/*
 * popcount.S - AVX2 optimized population count for array of unsigned long
 *
 * Computes counts[i] = popcount(a[i]) for i = 0..n-1
 * Uses SWAR algorithm on 256-bit vectors (4 elements per iteration)
 * Scalar fallback for remainder elements (1-3)
 */

.section .rodata
.align 32
# mask1 = 0x55555555 repeated 8 times (for SWAR step 1)
mask1:
    .long 0x55555555, 0x55555555, 0x55555555, 0x55555555
    .long 0x55555555, 0x55555555, 0x55555555, 0x55555555

# mask2 = 0x33333333 repeated 8 times (for SWAR step 2)
mask2:
    .long 0x33333333, 0x33333333, 0x33333333, 0x33333333
    .long 0x33333333, 0x33333333, 0x33333333, 0x33333333

# mask3 = 0x0F0F0F0F repeated 8 times (for SWAR step 3)
mask3:
    .long 0x0F0F0F0F, 0x0F0F0F0F, 0x0F0F0F0F, 0x0F0F0F0F
    .long 0x0F0F0F0F, 0x0F0F0F0F, 0x0F0F0F0F, 0x0F0F0F0F

# mul = 0x01010101 repeated 8 times (for horizontal sum via multiply)
mul:
    .long 0x01010101, 0x01010101, 0x01010101, 0x01010101
    .long 0x01010101, 0x01010101, 0x01010101, 0x01010101

# vpermd control: gather even dwords (0,2,4,6) after pairwise add
vpermd_ctrl:
    .long 0, 2, 4, 6, 0, 0, 0, 0

.section .text
.globl popcount
.type popcount, @function
popcount:
    # ---------- Prologue ----------
    # RDI = n, RSI = a, RDX = counts
    # Save n for remainder calculation
    mov     %rdi, %r8            # R8 = n (will become remainder)
    mov     %rdi, %rcx           # RCX = n
    shr     $2, %rcx             # RCX = n / 4 (vector loop iterations)
    and     $3, %r8              # R8 = n % 4 (scalar tail count)

    # Load vector constants (once)
    vmovdqa mask1(%rip), %ymm3
    vmovdqa mask2(%rip), %ymm4
    vmovdqa mask3(%rip), %ymm5

    # Load scalar constants (for tail loop)
    mov     $0x5555555555555555, %r9
    mov     $0x3333333333333333, %r10
    mov     $0x0F0F0F0F0F0F0F0F, %r11

    # Save callee-saved register for mul constant
    push    %r12
    mov     $0x0101010101010101, %r12

    # Skip vector loop if n < 4
    test    %rcx, %rcx
    jz      .Ltail

    # ---------- Vector Loop (4 elements per iteration) ----------
.Lvector_loop:
    # Load 4 x unsigned long (32 bytes) unaligned
    vmovdqu (%rsi), %ymm0

    # ---- SWAR Step 1: v -= (v >> 1) & 0x55555555 ----
    vmovdqa %ymm0, %ymm1
    vpsrld  $1, %ymm1, %ymm1
    vpand   %ymm3, %ymm1, %ymm1
    vpsubd  %ymm1, %ymm0, %ymm0

    # ---- SWAR Step 2: v = (v & 0x33333333) + ((v >> 2) & 0x33333333) ----
    vmovdqa %ymm0, %ymm1
    vpsrld  $2, %ymm1, %ymm1
    vpand   %ymm4, %ymm1, %ymm1
    vpand   %ymm4, %ymm0, %ymm0
    vpaddd  %ymm1, %ymm0, %ymm0

    # ---- SWAR Step 3: v = (v + (v >> 4)) & 0x0F0F0F0F ----
    vmovdqa %ymm0, %ymm1
    vpsrld  $4, %ymm1, %ymm1
    vpaddd  %ymm1, %ymm0, %ymm0
    vpand   %ymm5, %ymm0, %ymm0

    # ---- Horizontal sum per dword: multiply by 0x01010101, shift 24 ----
    vpmulld mul(%rip), %ymm0, %ymm0
    vpsrld  $24, %ymm0, %ymm0     # each dword now holds popcount of 32-bit half (0..32)

    # ---- Pairwise add adjacent dwords to get 64-bit popcounts ----
    # YMM0: [p0_lo, p0_hi, p1_lo, p1_hi, p2_lo, p2_hi, p3_lo, p3_hi]
    vpshufd $0xB1, %ymm0, %ymm1   # swap adjacent dwords in each 128-bit lane (0<->1, 2<->3)
    vpaddd  %ymm1, %ymm0, %ymm0   # even dwords (0,2,4,6) now hold 64-bit popcounts

    # ---- Gather the four even dwords (indices 0,2,4,6) ----
    vpermd  vpermd_ctrl(%rip), %ymm0, %ymm1

    # ---- Zero-extend 4 dwords to 4 qwords and store ----
    vpmovzxdq %xmm1, %ymm1        # XMM1 (low 128 of YMM1) -> YMM1 (4 qwords)
    vmovdqu   %ymm1, (%rdx)       # store 4 x long (32 bytes)

    # Advance pointers
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvector_loop

    # ---------- Scalar Tail Loop (0-3 elements) ----------
.Ltail:
    test    %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    mov     (%rsi), %rax          # load unsigned long

    # 64-bit SWAR popcount
    mov     %rax, %rcx
    shr     $1, %rcx
    and     %r9, %rcx
    sub     %rcx, %rax

    mov     %rax, %rcx
    shr     $2, %rcx
    and     %r10, %rcx
    and     %r10, %rax
    add     %rcx, %rax

    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax
    and     %r11, %rax

    imul    %r12, %rax            # multiply by 0x0101010101010101
    shr     $56, %rax             # extract byte sum

    mov     %rax, (%rdx)          # store long

    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .Lscalar_loop

.Ldone:
    pop     %r12
    vzeroupper
    ret

.size popcount, .-popcount
