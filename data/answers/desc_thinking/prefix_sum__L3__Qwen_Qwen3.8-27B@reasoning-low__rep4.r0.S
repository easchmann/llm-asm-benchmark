    .text
    .globl prefix_sum
    .type  prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
#
# Computes out[i] = a[0] + a[1] + ... + a[i]
#
# Strategy: process 4 elements per iteration using AVX2 (ymm = 4×64-bit).
# Within each group, compute the 4-element prefix sum via two rounds of
# masked adds, then add the scalar running sum (broadcast) to all lanes.
# The new running sum is the last lane of the result.

prefix_sum:
    mov     rax, rdi              # rax = n
    mov     rcx, rsi              # rcx = input pointer
    mov     r8, rdx               # r8  = output pointer
    xor     r10, r10              # r10 = running sum (starts at 0)

    # Number of full 4-element groups
    shr     rax, 2
    jz      .Ltail

.Lmain_loop:
    # Load 4 elements (32 bytes) from input
    vmovdqu ymm1, [rcx]
    add     rcx, $32

    # --- 4-element inclusive prefix sum within the group ---
    # After step 1: [x0, x0+x1, x2, x2+x3]
    vpand   ymm2, ymm1, [rip + .mask1]   # [0, x1, 0, x3]
    vpaddq  ymm1, ymm1, ymm2              # [x0, x0+x1, x2, x2+x3]

    # After step 2: [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
    vpand   ymm2, ymm1, [rip + .mask2]   # [x0, x0+x1, 0, 0]
    vpaddq  ymm1, ymm1, ymm2              # [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]

    # Add the running sum to every lane
    movq    xmm2, r10
    vbroadcastsd ymm2, xmm2
    vpaddq  ymm1, ymm1, ymm2

    # Store 4 results
    vmovdqu [r8], ymm1
    add     r8, $32

    # Update running sum = lane 3 (the full group sum + old running sum)
    vextracti128 xmm2, ymm1, $1
    psrldq   xmm2, $8
    movq     r10, xmm2

    dec     rax
    jnz     .Lmain_loop

# --- Tail: handle remaining 0–3 elements scalar ---
.Ltail:
    mov     rax, rdi
    and     rax, $3
    jz      .Ldone

.Ltail_loop:
    mov     r11, [rcx]
    add     r10, r11
    mov     [r8], r10
    add     rcx, $8
    add     r8, $8
    dec     rax
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, . - prefix_sum

# --- SIMD masks (32-byte aligned) ---
    .align 32
.mask1:
    .quad  $0, -1, $0, -1        # lanes: [0, 1, 0, 1]  – pair-add within halves
.mask2:
    .quad  -1, -1, $0, $0        # lanes: [1, 1, 0, 0]  – carry low half to high half
