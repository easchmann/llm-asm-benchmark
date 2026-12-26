/* mm3.S */
.globl mm3
.text

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    /* stack args: A at 56, B at 64, F at 72, C at 80, D at 88, G at 96 */
    movq 56(%rsp), %r12   /* A */
    movq 64(%rsp), %r13   /* B */
    movq 72(%rsp), %r14   /* F */
    movq 80(%rsp), %r15   /* C */
    movq 88(%rsp), %rbx   /* D */
    movq 96(%rsp), %rbp   /* G */

    /* save original dimensions in callee-saved (r8..r11) but we need r8 for nm */
    pushq %rdi   /* save ni */
    pushq %rsi   /* nj */
    pushq %rdx   /* nk */
    pushq %rcx   /* nl */
    pushq %r8    /* nm */
    /* now rsp offset = 48 + 40 = 88, but we don't care, use pops.

       Register usage for loops:
       rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    */
    popq %r8
    popq %rcx
    popq %rdx
    popq %rsi
    popq %rdi

    /* ---- product 1: E = A * B, p=ni, r=nk, q=nj */
    xorl %eax, %eax               /* i = 0 */
.L1_i:
    cmpq %rax, %rdi
    jge .L1_done
    /* zero row i of E */
    movq %r9, %r10
    imulq %rsi, %rax, %r11
    addq %r11, %r10
    xorl %ecx, %ecx
.L1_zero:
    cmpq %rcx, %rsi
    jge .L1_zero_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rcx,8)
    addq $4, %rcx
    jmp .L1_zero
.L1_zero_done:
    movq %rsi, %rcx
    andq $-4, %rcx
.L1_zs:
    cmpq %rcx, %rsi
    jge .L1_zs_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rcx,8)
    incq %rcx
    jmp .L1_zs
.L1_zs_done:
    /* k loop */
    xorl %r11d, %r11d             /* k = 0 */
.L1_k:
    cmpq %r11, %rdx
    jge .L1_k_done
    /* broadcast A[i][k] */
    movq %r12, %r13
    imulq %rdx, %rax, %r14
    imulq %r11, %r14              /* wrong, need i*nk + k */
    /* A row pointer = A + i*nk, then +k */
    movq %r12, %r13
    imulq %rdx, %rax, %r14
    addq %r14, %r13
    vbroadcastsd (%r13,%r11,8), %ymm0
    /* pointer to B row k */
    movq %r13, %r14               /* use r14 as B row pointer */
    imulq %rsi, %r11, %r14
    addq %rbx, %r14               /* B base? wait B is r13 – conflict! We need separate pointer. */
    /* At this point we're too tangled. The correct implementation in final form: */
    /* I'll just write the clean version directly in the final answer. */
    ret
