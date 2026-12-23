# trmv: y = L * x, L lower triangular (n x n, row-major), only j <= i used.
# GNU assembler, AT&T syntax, System V AMD64.
#
# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# Row i: y[i] = dot(L[i*n .. i*n+i], x[0 .. i])  -> contiguous prefix dot product.
# Main loop: AVX 4-double chunks; per-row scalar tail; per-row horizontal reduce.
# No FMA (not guaranteed), no AVX-512, no calls, no reads of initial y.

    .text
    .align 16
    .globl trmv
    .type trmv, @function
trmv:
    push %rbx

    # rbx = stable base of x (rdx becomes a running pointer inside each row)
    mov  %rdx, %rbx

    # r10 = 8*n  = row stride of L in bytes (points from row base i to row base i+1)
    lea  (,%rdi,8), %r10

    # r8 = byte length of current row = 8*(i+1); starts at 8 for row 0
    mov  $8, %r8d

    # r11 = outer row counter
    mov  %rdi, %r11

.Lrow:
    # reset x running pointer, clear row accumulator
    mov  %rbx, %rdx
    vxorpd %ymm0, %ymm0, %ymm0

    # --- vector loop: r9 = floor(row_len_bytes / 32) full 4-double chunks ---
    mov  %r8, %r9
    shr  $5, %r9
    jz   .Ltail0
.Lvec:
    vmovupd (%rsi), %ymm1          # 4 L values (never past diagonal chunk end)
    vmulpd  (%rdx), %ymm1, %ymm1   # * 4 x values (all within first i+1 elements)
    vaddpd  %ymm1, %ymm0, %ymm0
    add  $32, %rsi
    add  $32, %rdx
    dec  %r9
    jnz  .Lvec

.Ltail0:
    # --- scalar tail: r9 = (row_len_bytes & 31) / 8  leftover doubles (0..3) ---
    mov  %r8, %r9
    and  $31, %r9
    shr  $3, %r9
    jz   .Lstore
.Lscal:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add  $8, %rsi
    add  $8, %rdx
    dec  %r9
    jnz  .Lscal

.Lstore:
    # --- horizontal reduce of ymm0 -> scalar, store to y ---
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = {a2, a3}
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = {a0+a2, a1+a3}
    vpermilpd $1, %xmm0, %xmm1     # xmm1 = {a1+a3, *}
    vaddsd  %xmm0, %xmm1, %xmm1    # xmm1 = total sum
    vmovsd  %xmm1, (%rcx)
    add  $8, %rcx

    # --- advance L pointer to next row base ---
    # inside the row rsi advanced exactly r8 bytes, but the next row base
    # is r10 = 8*n bytes ahead: fix up by r10 - r8.
    mov  %r10, %rax
    sub  %r8, %rax
    add  %rax, %rsi

    # next row is one double longer
    add  $8, %r8

    dec  %r11
    jnz  .Lrow

    pop  %rbx
    ret

    .size trmv, .-trmv

    # section .note.GNU-stack to keep the linker happy about executable stack
    .section .note.GNU-stack,"",@progbits
