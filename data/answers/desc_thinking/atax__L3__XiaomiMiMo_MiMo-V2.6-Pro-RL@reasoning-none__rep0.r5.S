    .text
    .globl atax
    .type  atax, @function

atax:
    pushq  %rbx
    pushq  %rbp
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    /* callee-saved registers hold the constants (never clobbered) */
    movq   %rdi, %r14          /* m        */
    movq   %rsi, %r15          /* n        */
    movq   %rdx, %rbx          /* A base   */
    movq   %rcx, %rbp          /* x base   */
    movq   %r8,  %r12          /* y base   */
    movq   %r9,  %r13          /* tmp base */

    /* ---------- tmp[i] = A[i,:] . x  ---------- */
    movq   %r14, %r8
    testq  %r8, %r8
    jz     .Lzero_y

    movq   %rbx, %rdi          /* A row cursor   */
    movq   %r13, %r10          /* tmp write cursor */

.Lrow1:
    vxorpd %ymm0, %ymm0, %ymm0
    movq   %rdi, %rax          /* A operand cursor */
    movq   %rbp, %rsi          /* x operand cursor */
    movq   %r15, %rcx          /* n */

    cmpq   $4, %rcx
    jb     .Lrem1

.Lvec1:
    vmovupd (%rax), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $32, %rax
    addq    $32, %rsi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lvec1

.Lrem1:
    testq  %rcx, %rcx
    jz     .Lsum1

.Lscal1:
    vmovsd (%rax), %xmm1
    vmulsd (%rsi), %xmm1, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscal1

.Lsum1:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0
    vmovsd   %xmm0, (%r10)
    addq     $8, %r10

    movq    %r15, %rax          /* row stride = n*8 */
    shlq    $3, %rax
    addq    %rax, %rdi

    decq    %r8
    jnz     .Lrow1

    /* ---------- zero y[0..n-1] ---------- */
.Lzero_y:
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %rax
    movq    %r15, %rcx

    cmpq    $4, %rcx
    jb      .Lrem2

.Lvec2:
    vmovupd  %ymm0, (%rax)
    addq     $32, %rax
    subq     $4, %rcx
    cmpq     $4, %rcx
    jae      .Lvec2

.Lrem2:
    testq    %rcx, %rcx
    jz       .Lpre2

.Lscal2:
    vmovsd   %xmm0, (%rax)
    addq     $8, %rax
    decq     %rcx
    jnz      .Lscal2

    /* ---------- y += A[i,:].^T * tmp[i]  for all rows ---------- */
.Lpre2:
    movq    %r14, %r8
    testq   %r8, %r8
    jz      .Ldone

    movq    %rbx, %rdi          /* A row cursor  */
    movq    %r13, %r10          /* tmp read cursor */

.Lrow2:
    vmovsd       (%r10), %xmm5
    vbroadcastsd %xmm5, %ymm5

    movq   %r12, %rax          /* y cursor       */
    movq   %rdi, %rsi          /* A row cursor   */
    movq   %r15, %rcx          /* n              */

    cmpq   $4, %rcx
    jb     .Lrem3

.Lvec3:
    vmovupd  (%rsi), %ymm1
    vmulpd   %ymm5, %ymm1, %ymm2
    vaddpd   (%rax), %ymm2, %ymm3
    vmovupd  %ymm3, (%rax)
    addq     $32, %rax
    addq     $32, %rsi
    subq     $4, %rcx
    cmpq     $4, %rcx
    jae      .Lvec3

.Lrem3:
    testq   %rcx, %rcx
    jz      .Lnext3

.Lscal3:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm2
    vaddsd  (%rax), %xmm2, %xmm3
    vmovsd  %xmm3, (%rax)
    addq    $8, %rax
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscal3

.Lnext3:
    movq   %r15, %rax          /* n*8 */
    shlq   $3, %rax
    addq   %rax, %rdi          /* next A row */
    addq   $8, %r10            /* next tmp entry */
    decq   %r8
    jnz    .Lrow2

.Ldone:
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbp
    popq   %rbx
    ret

    .size atax, .-atax
