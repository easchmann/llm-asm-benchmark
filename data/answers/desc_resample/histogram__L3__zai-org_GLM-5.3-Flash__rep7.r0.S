# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 calling convention:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
#
# Counts occurrences of each value v in data (0 <= v < nbins) and stores
# the count for value b in hist[b]. The output array is zeroed first
# (vectorized when possible), then data is scanned one element at a time,
# incrementing the corresponding bin with a simple memory-accumulate.

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    # Save callee-saved registers used for the loops
    push    %rbx
    push    %r12
    push    %r13

    mov     %rdx, %r12          # r12 = nbins  (bin loop counter)
    mov     %rcx, %r13          # r13 = hist   (base pointer)
    mov     %rdi, %rbx          # rbx = remaining elements of data
    test    %rdi, %rdi          # n >= 1 guaranteed, but be safe
    jz      .Ldone_hist

    # ------------------------------------------------------------------
    # Zero the histogram: hist[0 .. nbins-1] = 0
    # Use 32-byte AVX stores when the array is large enough and aligned
    # enough; use 16-byte SSE stores otherwise; fall back to scalar for
    # the tail.
    # ------------------------------------------------------------------
    xor     %eax, %eax
    cmp     $4, %r12            # need at least 4 longs (32 bytes)
    jb      .Lzero_sse

    # Try 32-byte stores (alignment not required, but keep it simple)
    vpxor   %ymm0, %ymm0, %ymm0
    mov     %r12, %rax
    shr     $2, %rax            # number of 4-long groups
    lea     (,%rax,4), %r8      # r8 = 4*groups  (longs zeroed)
    test    %rax, %rax
    jz      .Lzero_sse
    mov     %r13, %r11
    xor     %r9d, %r9d
.Lzero_ymm_loop:
    vmovdqu %ymm0, (%r11, %r9, 8)
    add     $32, %r9
    cmp     %r8, %r9
    jb      .Lzero_ymm_loop
    mov     %r8, %rax
    # fall through: eax = number of longs zeroed so far

.Lzero_sse:
    mov     %r12, %r10
    sub     %rax, %r10          # r10 = longs remaining
    cmp     $2, %r10
    jb      .Lzero_scalar

    movq    $0, %xmm0
    mov     %r10, %r8
    shr     $1, %r8             # number of 2-long groups
    lea     (,%rax,8), %r11     # byte offset into hist = 8*rax
    xor     %r9d, %r9d
.Lzero_sse_loop:
    movups  %xmm0, (%r13, %r11)
    add     $16, %r11
    inc     %r9
    cmp     %r8, %r9
    jb      .Lzero_sse_loop
    lea     (,%r8,2), %rax      # longs zeroed so far

.Lzero_scalar:
    lea     (%r13, %rax, 8), %r11   # hist + rax
.Lzero_scalar_loop:
    cmp     %r12, %rax
    jae     .Lzero_done
    movq    $0, (%r11)
    add     $8, %r11
    inc     %rax
    jmp     .Lzero_scalar_loop

.Lzero_done:
    # ------------------------------------------------------------------
    # Main counting loop:
    #   for i in [0, n):  hist[data[i]]++
    # ------------------------------------------------------------------
    mov     %rsi, %r10          # r10 = data pointer
.Ldata_loop:
    mov     (%r10), %rax        # rax = data[i]  (0 <= rax < nbins)
    incl    (%r13, %rax, 4)     # 32-bit increment: counts can never
                                # overflow 32 bits since n fits in long
                                # but keep it conservative: use incl on
                                # low 32 bits of hist[b]; the upper 32
                                # bits are already zero from zeroing.
    add     $8, %r10
    dec     %rbx
    jnz     .Ldata_loop

.Ldone_hist:
    pop     %r13
    pop     %r12
    pop     %rbx
    xor     %eax, %eax
    ret

    .size   histogram, .-histogram
