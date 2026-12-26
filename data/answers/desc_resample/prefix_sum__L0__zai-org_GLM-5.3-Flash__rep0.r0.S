/*  prefix_sum(long n, const long *a, long *out)
 *  System V AMD64: rdi = n, rsi = a, rdx = out
 *
 *  Computes the running (inclusive) prefix sums of a[] into out[].
 *  Main loop processes 4 elements per iteration with AVX2:
 *
 *    v       = [v0        v1        v2        v3      ]
 *    t       = v + [0 v0 v1 v2] = [v0  v0+v1  v1+v2  v2+v3]
 *    t       = t + [0 0 t0 t1] = [v0  v0+v1  v0+v1+v2  v0+v1+v2+v3]
 *    result  = t + carry   (carry = running total of all earlier blocks)
 *    carry   = broadcast(result[3])
 *
 *  Remaining 1..3 elements are handled with a scalar loop.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        /* running total (broadcast to all lanes), starts at 0 */
        vpxor   xmm4, xmm4, xmm4

        mov     r8, rdi
        and     r8, 3                   /* tail element count = n % 4       */
        mov     r10, rdi
        sub     r10, r8                 /* elements covered by vector loop  */
        shl     r10, 3                  /* ... as a byte count              */
        xor     eax, eax                /* byte offset = 0                  */

.Lblock_loop:
        cmp     rax, r10
        jae     .Ltail

        vmovdqu ymm0, [rsi + rax]               /* v = [v0 v1 v2 v3]        */
        vpermq  ymm1, ymm0, 0x90                /* [v0 v0 v1 v2]            */
        vpand   ymm1, ymm1, [rip + .LmaskL3]    /* [0 v0 v1 v2]             */
        vpaddq  ymm1, ymm1, ymm0                /* [v0 v0+v1 v1+v2 v2+v3]   */
        vpermq  ymm2, ymm1, 0x40                /* [t0 t0 t0 t1]            */
        vpand   ymm2, ymm2, [rip + .LmaskH2]    /* [0 0 t0 t1]              */
        vpaddq  ymm1, ymm1, ymm2                /* in-block prefix sums     */
        vpaddq  ymm1, ymm1, ymm4                /* add running total        */
        vmovdqu [rdx + rax], ymm1               /* store 4 outputs          */
        vpermq  ymm4, ymm1, 0xFF                /* carry = broadcast(lane3) */

        add     rax, 32
        jmp     .Lblock_loop

.Ltail:
        vpextrq r9, xmm4, 0                     /* scalar running total     */
        mov     rcx, r10
        shr     rcx, 3                          /* start element index      */
.Ltail_loop:
        cmp     rcx, rdi
        jae     .Ldone
        add     r9, [rsi + rcx*8]
        mov     [rdx + rcx*8], r9
        inc     rcx
        jmp     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, . - prefix_sum

        .section .rodata
        .align 32
.LmaskL3:
        .quad 0, -1, -1, -1     /* keep everything except lane 0 */
.LmaskH2:
        .quad 0, 0, -1, -1      /* keep only lanes 2 and 3       */
