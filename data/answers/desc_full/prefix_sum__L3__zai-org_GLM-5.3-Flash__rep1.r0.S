# void prefix_sum(long n, const long *a, long *out)
# Computes inclusive prefix sums of a[0..n-1] into out[0..n-1].
#
# Strategy:
#   - Process 4 elements at a time using AVX2 (ymm = 4 x 64-bit lanes).
#     An inclusive scan of 4 lanes needs log2(4) = 2 in-register steps:
#       step 1 (shift by 1 lane):  b[i] = a[i] + a[i-1]
#       step 2 (shift by 2 lanes): c[i] = b[i] + b[i-2]
#     A zero is blended into the "incoming" lanes of each shifted operand.
#   - The running total carried across blocks is broadcast to all lanes
#     before each store, and re-extracted from lane 3 after the store.
#   - Remaining 1..3 elements are handled with a scalar loop.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor     %eax, %eax              # carry (running total) = 0
    vpxor   %xmm3, %xmm3, %xmm3     # ymm3 = 0 (source for blends)

.block_loop:
    cmp     $4, %rdi
    jb      .Lremainder

    vmovdqu (%rsi), %ymm0          # ymm0 = [a0 a1 a2 a3]

    # --- step 1: add a[] shifted by one lane, lane 0 zeroed ---
    vpermq   $0x90, %ymm0, %ymm1   # ymm1 = [a0 a0 a1 a2]  (dst0=src0,dst1=src0,dst2=src1,dst3=src2)
    vpblendd $0x03, %ymm3, %ymm1, %ymm1   # ymm1 = [0 a0 a1 a2] (zero qword lane 0)
    vpaddq   %ymm1, %ymm0, %ymm0   # ymm0 = [a0, a0+a1, a1+a2, a2+a3]

    # --- step 2: add result shifted by two lanes, lanes 0-1 zeroed ---
    vpermq   $0x40, %ymm0, %ymm1   # ymm1 = [b0 b0 b0 b1]
    vpblendd $0x0F, %ymm3, %ymm1, %ymm1   # ymm1 = [0 0 b0 b1]
    vpaddq   %ymm1, %ymm0, %ymm0   # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # --- add carry from previous blocks ---
    vpbroadcastq %rax, %ymm2
    vpaddq   %ymm2, %ymm0, %ymm0

    vmovdqu  %ymm0, (%rdx)

    # new carry = total of this block = lane 3 of ymm0
    vextracti128 $1, %ymm0, %xmm1
    vpextrq  $1, %xmm1, %rax

    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    jmp     .block_loop

.Lremainder:
    # handle remaining 0..3 elements (up to 3) scalar
    test    %rdi, %rdi
    jz      .Ldone
.Lrem_loop:
    add     (%rsi), %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lrem_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, . - prefix_sum
