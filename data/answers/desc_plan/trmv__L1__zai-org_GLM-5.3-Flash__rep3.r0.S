# void trmv(long n, const double *L, const double *x, double *y)
#   y[i] = sum_{j=0..i} L[i][j] * x[j]   (lower triangle, row-major)
# GNU as, AT&T syntax, System V x86-64. Uses SSE2/AVX (256-bit), no AVX-512.

    .text
    .globl trmv
    .type trmv, @function
trmv:
    /* Save callee-saved registers we will occupy (ABI order). */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Register roles:
       rbp = n, r12 = L base, r13 = x base, r14 = y base,
       r15 = current row pointer (&L[i][0]), rbx = i (row index).
       rax/rdi/rcx/r8-r11, xmm/ymm = scratch. */
    mov %rdi, %rbp
    mov %rsi, %r12
    mov %rdx, %r13
    mov %rcx, %r14
    mov %r12, %r15          /* row pointer starts at L */
    xor %ebx, %ebx          /* i = 0 */

.Louter:
    lea 1(%rbx), %rdi       /* m = i + 1 : elements in this row */

    /* Stage A: vector loop, 8 doubles per iteration (2x unrolled),
       trip count = floor(m/8). Zero guard essential so dec/jnz
       never wraps for small m. */
    mov %rdi, %rcx
    shr $3, %rcx
    test %rcx, %rcx
    jz .Lvecdone

    vxorpd %ymm0, %ymm0, %ymm0      /* accumulator 0 */
    vxorpd %ymm1, %ymm1, %ymm1      /* accumulator 1 */
    mov %r15, %r8
    mov %r13, %r9
.Lvecl:
    vmovupd (%r8), %ymm2
    vmovupd 32(%r8), %ymm3
    vmovupd (%r9), %ymm4
    vmovupd 32(%r9), %ymm5
    vmulpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    add $64, %r8
    add $64, %r9
    dec %rcx
    jnz .Lvecl

    /* Fold the two accumulator chains. */
    vaddpd %ymm1, %ymm0, %ymm0
.Lvecdone:
    /* Horizontal reduction of the 4 partial sums. */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     /* low 64 bits = full dot product */

    /* Stage B: scalar tail for the remaining m & 7 elements. */
    mov %rdi, %rcx
    and $7, %rcx
    jz .Ltaildone
    mov %r15, %r10
    mov %r13, %r11
.Ltaill:
    vmovsd (%r10), %xmm1
    vmulsd (%r11), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %r10
    add $8, %r11
    dec %rcx
    jnz .Ltaill
.Ltaildone:

    /* Store y[i]; r14 always points at y[i]. */
    vmovsd %xmm0, (%r14)
    add $8, %r14

    /* Advance row pointer by n * 8 bytes (no imul needed). */
    mov %rbp, %rax
    shl $3, %rax
    add %rax, %r15

    inc %rbx
    cmp %rbp, %rbx
    jb .Louter

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    vzeroupper
    ret
    .size trmv, .-trmv
