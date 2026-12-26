/* void scal(long n, double a, double *x)
 * x[i] = a * x[i] for i = 0 .. n-1  (in place)
 * System V AMD64: rdi = n, xmm0 = a, rsi = x
 */
    .text
    .globl scal
    .type  scal, @function
scal:
    /* Save scalar a for the scalar tail loop */
    movapd     %xmm0, %xmm1

    /* Split n into vector part (n / 4) and tail part (n % 4) */
    mov        %rdi, %rdx          /* rdx = n */
    and        $3,  %edx           /* rdx = number of remaining scalar elements */
    shr        $2,  %rdi           /* rdi = number of 4-element (YMM) blocks */

    /* Broadcast a into all lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* ---- vector loop: 4 doubles per iteration ---- */
    test       %rdi, %rdi
    je         .Ltail
.Lvec:
    vmulpd     (%rsi), %ymm0, %ymm2
    vmovupd    %ymm2, (%rsi)
    add        $32, %rsi
    dec        %rdi
    jne        .Lvec

    /* ---- scalar tail: up to 3 remaining doubles ---- */
.Ltail:
    test       %rdx, %rdx
    je         .Ldone
.Lscalar:
    vmulsd     (%rsi), %xmm1, %xmm2
    vmovsd     %xmm2, (%rsi)
    add        $8, %rsi
    dec        %rdx
    jne        .Lscalar

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
