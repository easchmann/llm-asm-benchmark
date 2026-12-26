/* mm3.S -- three chained matrix multiplies, AVX2 */
/*  G = (A * B) * (C * D)   with scratch E = A*B, F = C*D */
/*  All matrices row-major, double precision. */

#include <asm/asm.h>

.section .text
.align 16
.globl mm3
.type mm3,@function
mm3:
        /* ---------- prologue ---------- */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* after 6 pushes (48 bytes) the stack arguments are at: */
        /* 56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F, */
        /* 80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G */

        /* sizes stay in registers: */
        /* rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E */

        /* ---------- 1) E = A * B  (ni x nk) * (nk x nj) ---------- */
        /* p = ni (rdi), r = nk (rdx), q = nj (rsi) */
        movq    %rdi, %rbx            /* rbx = i = 0 */
        movq    %rsi, %r10            /* r10 = q = nj */
        andq    $-4, %r10             /* r10 = q & -4 (vector columns) */
        movq    56(%rsp), %r12        /* r12 = A (base) */
        movq    64(%rsp), %r13        /* r13 = B (base) */
        movq    %r9, %r14             /* r14 = E (output) */
        vxorpd  %ymm3, %ymm3, %ymm3   /* ymm3 = 0.0 for zeroing */

1:      /* ----- outer loop over i (0..ni-1) ----- */
        testq   %rbx, %rbx
        jz      2f                    /* if ni == 0 skip (sizes >=1 per spec) */

        /* zero row i of E (q = nj elements) */
        movq    %r14, %rdi            /* rdi = &E[i*nj] */
        xorl    %eax, %eax
        testq   %r10, %r10
        jz      1f
        vmovupd %ymm3, (%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      1b
1:      cmpq    %rsi, %rax
        jae     2f
        vmovsd  %xmm3, (%rdi,%rax,8)
        incq    %rax
        jmp     1b

2:      /* ----- inner loop over k (0..nk-1) ----- */
        movq    %rdx, %rbp            /* rbp = k = 0 */
        movq    %r13, %r15            /* r15 = current row of B (starts at B) */
3:      cmpq    %rbp, %rdx
        je      5f                    /* k == nk -> next i */

        /* broadcast A[i* nk + k] */
        vbroadcastsd (%r12,%rbx,8), %ymm0   /* r12 = A, rbx = i, but need i*nk + k */
        /* Actually A[i* nk + k] = A + (i*nk + k)*8.
           We have r12 = A base. We can compute address as r12 + (rbx*nk + rbp)*8.
           But rbx is i, rbp is k. We'll keep a running pointer for row i of A? 
           Plan says r14 points at row i of Y (A) and advances 8*r each i.
           Let's adjust: we need a pointer to row i of A. We'll keep it in a register.
           We have r14 currently holding E base. We'll use r14 for row of A? 
           But we need E base for output. Let's use r11 for row of A (caller-saved). */

        /* Let's restructure to match plan:
           r13 = row i of X (E) - advances 8*q each i
           r14 = row i of Y (A) - advances 8*r each i
           r12 = base of Z (B)
           r15 = row k of Z (B) - advances 8*q each k
           We'll set these up before i-loop. */

        /* We'll redo the setup for each multiplication in a cleaner way.
           Since we have three multiplications, we'll write a macro or just replicate.
           For now, let's do it with explicit registers per multiplication. */

        /* We'll jump to a label for the first multiplication kernel. */
        jmp     .Lmul1_kernel

        /* We'll come back here after the kernel. */
.Lmul1_done:
        /* advance i */
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      1b                    /* next i */

        /* ---------- 2) F = C * D  (nj x nm) * (nm x nl) ---------- */
        /* p = nj (rsi), r = nm (r8), q = nl (rcx) */
        movq    %rsi, %rbx            /* i = 0 */
        movq    %rcx, %r10            /* q = nl */
        andq    $-4, %r10
        movq    80(%rsp), %r12        /* C base */
        movq    88(%rsp), %r13        /* D base */
        movq    72(%rsp), %r14        /* F base (output) */
        vxorpd  %ymm3, %ymm3, %ymm3

        jmp     .Lmul2_start

        /* ---------- 3) G = E * F  (ni x nj) * (nj x nl) ---------- */
        /* p = ni (rdi), r = nj (rsi), q = nl (rcx) */
        /* E is at r9, F is at 72(%rsp), G at 96(%rsp) */

        /* ... similar ... */

        /* ---------- epilogue ---------- */
.Lepilogue:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

/* We'll now write the three kernels as separate code blocks to avoid register confusion.
   We'll use the same register convention for each kernel:
     rdi = p (rows of Y and X)
     rsi = r (cols of Y = rows of Z)  [but we have r in different registers per mul]
     rdx = q (cols of Z and X)        [but q is nj, nl, nl]
   Actually the plan keeps sizes in original registers: ni in rdi, nj in rsi, nk in rdx, nl in rcx, nm in r8.
   We'll keep them there and load into kernel registers as needed.

   Let's define a macro for the kernel, but since we can't use macros in .S easily, we'll write three copies
   with adapted register assignments.

   Kernel registers (as per plan):
     rbx = i (0..p-1)
     r13 = pointer to row i of X (advances 8*q each i)
     r14 = pointer to row i of Y (advances 8*r each i)
     r12 = base of Z
     r15 = pointer to row k of Z (starts at Z for each i, advances 8*q each k)
     rbp = k (0..r-1)
     rax = j (column index)
     r10 = q & -4
     ymm0 = broadcast Y[i][k]
     ymm1 = Z[k][j] / X[i][j] load
     ymm2 = product

   We'll need to compute q & -4 for each multiplication. q is nj, nl, nl respectively.
   We'll keep the original q in a register (rsi, rcx, rcx) and compute r10 = q & -4.

   Let's write the first kernel in-line with labels. */

/* ----- Kernel 1: E = A * B ----- */
.Lmul1_start:
        /* rdi = ni, rsi = nj, rdx = nk */
        movq    %rdi, %rbx            /* i = 0 */
        movq    %rsi, %r10            /* q = nj */
        andq    $-4, %r10             /* r10 = nj & -4 */
        movq    56(%rsp), %r12        /* A base -> this is Y base */
        movq    64(%rsp), %r13        /* B base -> this is Z base */
        movq    %r9, %r14             /* E base -> this is X base */
        /* We need row pointers: 
           r13 (X row) = E + i*nj*8
           r14 (Y row) = A + i*nk*8
           r12 (Z base) = B
           r15 (Z row) = B + k*nj*8
        */
        /* We'll keep base pointers in other registers and compute row pointers each i.
           Let's use:
             r12 = A base (Y base)
             r13 = B base (Z base)
             r14 = E base (X base)
             r15 = temporary for Z row
        */
        vxorpd  %ymm3, %ymm3, %ymm3   /* zero vector */

.Lmul1_i_loop:
        /* zero row i of E */
        movq    %r14, %rax            /* rax = E base */
        leaq    (%rax,%rbx,8), %rdi   /* rdi = &E[i*nj] ? Wait, rbx is i, but we need i*nj. 
                                         We don't have nj in a register for scaling. 
                                         We'll keep a running pointer for row i of X (E) in r13 as per plan.
                                         Let's follow plan exactly:
                                         r13 = row i of X (advances 8*q each i)
                                         r14 = row i of Y (advances 8*r each i)
                                         So we need to initialize r13 = X base, r14 = Y base before i-loop.
                                         Then each i iteration we use r13 and r14, then add 8*q to r13, 8*r to r14.
        */
        /* Let's redo initialization for kernel 1: */
        /* We'll jump to a re-initialization. */
        jmp     .Lmul1_init

/* We'll write each kernel from scratch with the plan's register assignment. */
