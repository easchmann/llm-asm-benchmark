# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Computes, for each row i:
#   tmp[i] = sum_j A[i*n+j] * x[j]
#   y[i]   = alpha * tmp[i] + beta * sum_j B[i*n+j] * x[j]
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Uses 256-bit AVX (no AVX-512, no FMA dependency for the main path).

    .text
    .globl gesummv
    .type  gesummv, @function

# Argument arrival:
#   rdi  = n
#   xmm0 = alpha (low 64 bits)
#   xmm1 = beta  (low 64 bits)
#   rsi  = A
#   rdx  = B
#   rcx  = tmp
#   r8   = x
#   r9   = y
#
# Internal register usage (all caller-saved; no calls are made):
#   rdi  : row counter, counts down from n
#   rsi  : current A row base (advances by 8*n bytes per row)
#   rdx  : current B row base (advances by 8*n bytes per row)
#   rcx  : tmp write pointer (advances 8 bytes per row)
#   r8   : x base pointer (fixed)
#   r9   : y write pointer (advances 8 bytes per row)
#   rax  : byte offset j within current row (j*8)
#   r10  : vector-phase byte limit for the row: (8*n) & ~31
#   r11  : row length in bytes, 8*n
#   xmm0 : alpha (never modified)
#   xmm1 : beta  (never modified)
#   ymm2 : accumulator for A-sum (becomes tmp[i])
#   ymm3 : accumulator for B-sum (partial y[i])
#   ymm4,ymm5,ymm6,ymm7 : scratch for loads/multiplies

gesummv:
    # r11 = 8*n  (row length in bytes; 64-bit arithmetic, no overflow concern)
    lea     r11, [rdi*8]

.RowLoop:
    # --- per-row setup ---
    xor     eax, eax                # rax = byte offset j (starts at 0)
    mov     r10, r11
    and     r10, -32                # vector limit = 32 * floor(n/4)
    vxorpd  ymm2, ymm2, ymm2        # A-sum accumulator = 0
    vxorpd  ymm3, ymm3, ymm3        # B-sum accumulator = 0

    # --- vector phase: 4 doubles per iteration ---
.VecLoop:
    cmp     rax, r10
    jae     .Tail                   # zero-trip safe: skips when r10 == 0
    vmovupd ymm5, [r8 + rax]        # x[j..j+3]
    vmovupd ymm4, [rsi + rax]       # A[i][j..j+3]
    vmulpd  ymm4, ymm4, ymm5
    vaddpd  ymm2, ymm2, ymm4
    vmovupd ymm6, [rdx + rax]       # B[i][j..j+3]
    vmulpd  ymm6, ymm6, ymm5
    vaddpd  ymm3, ymm3, ymm6
    add     rax, 32
    jmp     .VecLoop

    # --- scalar tail: 0..3 elements, continues at the same byte offset ---
.Tail:
    cmp     rax, r11
    jae     .Reduce
    vmovsd  xmm5, [r8 + rax]        # x[j]
    vmovsd  xmm4, [rsi + rax]       # A[i][j]
    vmulsd  xmm4, xmm4, xmm5
    vaddsd  xmm2, xmm2, xmm4
    vmovsd  xmm6, [rdx + rax]       # B[i][j]
    vmulsd  xmm6, xmm6, xmm5
    vaddsd  xmm3, xmm3, xmm6
    add     rax, 8
    jmp     .Tail

    # --- horizontal reduction: 4 lanes (plus tail in lane 0) -> scalar ---
.Reduce:
    vextractf128 xmm4, ymm2, 1      # xmm4 = [s2, s3]
    vaddpd  xmm2, xmm2, xmm4        # [s0+s2, s1+s3]
    vhaddpd xmm2, xmm2, xmm2        # low lane = total sum

    vextractf128 xmm4, ymm3, 1
    vaddpd  xmm3, xmm3, xmm4
    vhaddpd xmm3, xmm3, xmm3        # low lane = total B-sum

    # --- combine and store: y[i] = alpha*tmp[i] + beta*partialB ---
    vmovsd  [rcx], xmm2             # tmp[i] = sumA
    vmulsd  xmm4, xmm0, xmm2        # alpha * tmp[i]
    vmulsd  xmm5, xmm1, xmm3        # beta  * sumB
    vaddsd  xmm4, xmm4, xmm5
    vmovsd  [r9], xmm4              # y[i]

    # --- advance row pointers ---
    add     rsi, r11                # next A row
    add     rdx, r11                # next B row
    add     rcx, 8                  # next tmp element
    add     r9, 8                   # next y element
    dec     rdi
    jnz     .RowLoop

    ret

    .size  gesummv, .-gesummv
