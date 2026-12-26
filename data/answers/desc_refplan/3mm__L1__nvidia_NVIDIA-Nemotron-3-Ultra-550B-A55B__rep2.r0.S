#include <x86intrin.h>

/* 
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Computes:
 *   E = A * B       (ni x nj = ni x nk * nk x nj)
 *   F = C * D       (nj x nl = nj x nm * nm x nl)
 *   G = E * F       (ni x nl = ni x nj * nj x nl)
 *
 * All matrices row‑major. E, F, G may be used as scratch; only G is checked.
 */

.section .text
.global mm3
.type   mm3, @function
mm3:
    /* ---------- prologue : save callee‑saved registers ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15            /* 6 pushes = 48 bytes */

    /* ---------- fetch stack parameters (now at +56 … +96) ---------- */
    movq    56(%rsp), %r11      /* A */
    movq    64(%rsp), %r10      /* B */
    movq    72(%rsp), %r8       /* F (input for 3rd product, output of 2nd) */
    movq    80(%rsp), %r9       /* C */
    movq    88(%rsp), %rax      /* D */
    movq    96(%rsp), %rcx      /* G */

    /* Registers that hold the original sizes (never modified) :
     *   %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm, %r9 = E
     * But %r8, %r9, %r10, %r11, %rax, %rcx are now used for pointers.
     * We'll copy sizes to temporaries when needed.
     */

    /* ============================================================
     * Product 1 : E = A * B   (p=ni, r=nk, q=nj)
     *   X = E (%r9), Y = A (%r11), Z = B (%r10)
     * ============================================================ */
    movq    %rdi, %r11          /* p = ni */
    movq    %rdx, %r12          /* r = nk */
    movq    %rsi, %r13          /* q = nj */
    movq    %r9,  %r14          /* X_base = E */
    movq    56(%rsp), %r15      /* Y_base = A */
    movq    64(%rsp), %rbx      /* Z_base = B */
    call    matmul_kernel       /* uses %r11=p, %r12=r, %r13=q, %r14=X, %r15=Y, %rbx=Z */

    /* ============================================================
     * Product 2 : F = C * D   (p=nj, r=nm, q=nl)
     *   X = F (72(%rsp)), Y = C (80(%rsp)), Z = D (88(%rsp))
     * ============================================================ */
    movq    %rsi, %r11          /* p = nj */
    movq    %r8,  %r12          /* r = nm */
    movq    %rcx, %r13          /* q = nl  (note: %rcx was nl, but we saved G in %rcx? Actually nl is in %rcx originally. We have nl in %rcx from the 4th arg. But we moved G to %rcx. We need to get nl from the original register. The 4th arg is nl in %rcx. We haven't changed %rcx until we did movq 96(%rsp), %rcx. So we lost nl. We should have saved nl. Let's fix: we have nl in the original %rcx. We can save it earlier. Let's adjust: before overwriting %rcx, save nl to a callee-saved register, say %rbp. But we pushed %rbp. We can use %rbp after restoring? No, we need it now. Better: use the stack slot for nl? The 4th arg is in %rcx on entry. We can save it to the stack before we clobber %rcx. Let's do that at the very beginning. We'll save nl, nm, etc. Actually we have the original registers: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E. We can keep them in those registers and not overwrite them. But we used %r8, %r9, %r10, %r11, %rax, %rcx for pointers. We overwrote %r8 (nm), %r9 (E), %rcx (nl). That's bad. We must preserve the original size registers. The plan says: "The sizes stay in rdi, rsi, rdx, rcx, r8 throughout and E stays in r9." So we must not modify rdi, rsi, rdx, rcx, r8, r9. We need to use other registers for pointers. We have rbx, rbp, r12, r13, r14, r15 saved. We can use them after saving. But we also need registers for the kernel. The plan uses rbx, r13, r14, rbp, r15, r12, rax, r10. That's exactly the registers we have (callee-saved plus rax, r10). So we should not use rdi, rsi, rdx, rcx, r8, r9 for pointers. We'll load the pointers into the working registers (rbx, r12, r13, r14, r15, etc.) and keep the sizes in rdi, rsi, rdx, rcx, r8, r9. Let's restart the implementation with that in mind. We'll rewrite the whole function properly. */ 

/* Abort this version and write a correct one below. */

