# mm3: G = (A*B) * (C*D)
# A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl (row-major)
# E (ni x nj) and F (nj x nl) used as scratch, G (ni x nl) is the output.
# GNU as, AT&T syntax, System V AMD64, AVX only (no AVX-512, no calls).

    .text
    .globl mm3
    .type mm3, @function

# MATMUL rows, inner, cols, left, right, out
# Computes out(rows x cols) = left(rows x inner) * right(inner x cols).
# Pointer/cursor walk: r13 (left row) advances 8 bytes per k step and thus
# lands on the next left row automatically; same for rdx vs the right matrix.
    .macro MATMUL rows, inner, cols, left, right, out
    movq \rows, %r12                  /* row-loop counter   */
    movq \inner, %r14                 /* inner dimension K  */
    movq \cols, %r15                  /* column count       */
    movq \left, %r13                  /* left base          */
    movq \right, %r11                 /* right base         */
    movq \out, %rbx                   /* output base        */
    leaq (,%r15,8), %r10              /* output row stride  */
.Lrow\@:
    /* ---- zero the current output row (cols doubles at %rbx) ---- */
    movq %rbx, %rsi
    movq %r15, %rcx
    vpxor %ymm3, %ymm3, %ymm3
.Lzvec\@:
    cmpq $4, %rcx
    jb .Lztail\@
    vmovupd %ymm3, (%rsi)
    addq $32, %rsi
    subq $4, %rcx
    jmp .Lzvec\@
.Lztail\@:
    testq %rcx, %rcx
    jz .Lkinit\@
    vmovsd %xmm3, (%rsi)
    addq $8, %rsi
    decq %rcx
    jmp .Lztail\@
.Lkinit\@:
    movq %r11, %rdx                   /* right-matrix row cursor */
    movq %r14, %rdi                   /* k counter for this row  */
.Lkloop\@:
    vbroadcastsd (%r13), %ymm0        /* Left[r][k] in all lanes (low lane = scalar) */
    addq $8, %r13                     /* walk to Left[r][k+1]; ends at Left[r+1][0]  */
    movq %rbx, %rsi
    movq %r15, %rcx
.Lavec\@:
    cmpq $4, %rcx
    jb .Latail\@
    vmovupd (%rsi), %ymm1
    vmulpd (%rdx), %ymm0, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx
    jmp .Lavec\@
.Latail\@:
    testq %rcx, %rcx
    jz .Lknext\@
    vmovsd (%rdx), %xmm1
    vmulsd (%rdx), %xmm0, %xmm1
    vaddsd (%rsi), %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jmp .Latail\@
.Lknext\@:
    decq %rdi
    jnz .Lkloop\@
    addq %r10, %rbx                   /* next output row; rdx is back at right base+k*8? no: */
    decq %r12
    jnz .Lrow\@
    .endm

mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    /* stash the five size args (rdi,rsi,rdx,rcx,r8) on the stack */
    pushq %rdi                        /* ni at rsp+32 */
    pushq %rsi                        /* nj at rsp+24 */
    pushq %rdx                        /* nk at rsp+16 */
    pushq %rcx                        /* nl at rsp+8  */
    pushq %r8                         /* nm at rsp+0  */
    /* stack args now: A=rsp+96, B=rsp+104, F=rsp+112, C=rsp+120,
       D=rsp+128, G=rsp+136 */

    movq %r9, %rbp                    /* E base, kept for pass 3 */

    /* Pass 1: E(ni x nj) = A(ni x nk) * B(nk x nj) */
    MATMUL 32(%rsp), 16(%rsp), 24(%rsp), 96(%rsp), 104(%rsp), %rbp

    /* Pass 2: F(nj x nl) = C(nj x nm) * D(nm x nl) */
    MATMUL 24(%rsp), 0(%rsp), 8(%rsp), 120(%rsp), 128(%rsp), 112(%rsp)

    /* Pass 3: G(ni x nl) = E(ni x nj) * F(nj x nl) */
    MATMUL 32(%rsp), 24(%rsp), 8(%rsp), %rbp, 112(%rsp), 136(%rsp)

    addq $40, %rsp                    /* drop the saved size args */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm3, .-mm3
