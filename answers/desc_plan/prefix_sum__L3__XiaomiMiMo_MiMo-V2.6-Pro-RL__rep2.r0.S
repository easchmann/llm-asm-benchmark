    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    push    %rbx                    /* callee-saved: block counter      */
    push    %r12                    /* callee-saved: tail counter       */

    mov     %rdi, %rbx              /* rbx = n >> 2   (B: 32-byte blocks)*/
    shr     $2, %rbx
    mov     %rdi, %r12              /* r12 = n & 3    (T: tail elements)*/
    and     $3, %r12

    vpxor   %ymm6, %ymm6, %ymm6     /* accumulator; lane 3 is the total */
    vpxor   %ymm7, %ymm7, %ymm7     /* zero vector for blending         */

    test    %rbx, %rbx
    jz      .Ltail_extract

    .align  16
.Lblock:
    vmovdqu (%rsi), %ymm0           /* v = [v0, v1, v2, v3]             */
    vpermq  $0x90, %ymm0, %ymm1
    vpblendq $0x01, %ymm7, %ymm1, %ymm1   /* [0, v0, v1, v2]          */
    vpaddq  %ymm1, %ymm0, %ymm2     /* p1 = [v0, v0+v1, v1+v2, v2+v3]] */
    vpermq  $0x40, %ymm2, %ymm3
    vpblendq $0x03, %ymm7, %ymm3, %ymm3   /* [0, 0, p1[0], p1[1]]     */
    vpaddq  %ymm3, %ymm2, %ymm4     /* p2 = within-block prefix sums    */
    vpermq  $0xFF, %ymm6, %ymm5     /* broadcast running total          */
    vpaddq  %ymm5, %ymm4, %ymm4     /* add running total to all lanes   */
    vmovdqu %ymm4, (%rdx)           /* store out[4b .. 4b+3]            */
    vmovdqa %ymm4, %ymm6            /* new total lives in lane 3        */
    add     $32, %rsi
    add     $32, %rdx
    dec     %rbx
    jnz     .Lblock

.Ltail_extract:
    vpermq  $0xFF, %ymm6, %ymm5     /* total in every lane              */
    vmovq   %xmm5, %rax             /* rax = running total              */

    test    %r12, %r12
    jz      .Ldone

    .align  16
.Ltail:
    movq    (%rsi), %rcx
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %r12
    jnz     .Ltail

.Ldone:
    vzeroupper
    pop     %r12
    pop     %rbx
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
