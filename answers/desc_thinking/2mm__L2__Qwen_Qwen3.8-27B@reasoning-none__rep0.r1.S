/*
 * mm2: D = alpha * A * B * C + beta * D
 *
 * A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl (in/out), tmp: ni x nj
 * All row-major, double precision.
 */

    .globl mm2
    .text

mm2:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    sub     $32, %rsp

    /* Save arguments to local variables and callee-saved regs */
    /* r14 = ni, r15 = nj */
    mov     %rdi, %r14
    mov     %rsi, %r15

    /* r12 = nk, r13 = nl */
    mov     %rdx, %r12
    mov     %rcx, %r13

    /* Load pointers from stack */
    mov     8(%rsp), %rbx         /* B */
    mov     16(%rsp), %r12        /* C - but r12 = nk! Conflict. */
    
    /* Let me use different regs. Save C and D to stack locals. */
    mov     16(%rsp), 0(%rsp)     /* C ptr at [rsp] */
    mov     24(%rsp), 8(%rsp)     /* D ptr at [rsp+8] */
    movsd   %xmm0, 16(%rsp)       /* alpha at [rsp+16] */
    movsd   %xmm1, 24(%rsp)       /* beta at [rsp+24] */
    
    /* Now:
       r14 = ni
       r15 = nj
       r12 = nk
       r13 = nl
       rbx = B
       r8  = tmp
       r9  = A
       [rsp+0] = C
       [rsp+8] = D
       [rsp+16] = alpha
       [rsp+24] = beta
    */

    /*
     * Step 1: tmp = alpha * (A * B)
     */
    xor     %rax, %rax            /* i */
.Ls1_outer:
    cmp     %rax, %r14
    jge     .Ls1_done

    xor     %rdx, %rdx            /* j */
.Ls1_middle:
    cmp     %rdx, %r15
    jge     .Ls1_mid_done

    xorpd   %xmm0, %xmm0
    xor     %r10, %r10            /* k */
.Ls1_inner:
    cmp     %r10, %r12
    jge     .Ls1_in_done

    /* A[i][k] = A[i*nk + k] */
    mov     %r12, %r11
    imul    %rax, %r11
    add     %r10, %r11
    movsd   (%r9, %r11, 8), %xmm2

    /* B[k][j] = B[k*nj + j] */
    mov     %r15, %r11
    imul    %r10, %r11
    add     %rdx, %r11
    movsd   (%rbx, %r11, 8), %xmm3

    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    inc     %r10
    jmp     .Ls1_inner
.Ls1_in_done:

    movsd   16(%rsp), %xmm1       /* alpha */
    mulsd   %xmm1, %xmm0

    /* tmp[i][j] = tmp[i*nj + j] */
    mov     %r15, %r11
    imul    %rax, %r11
    add     %rdx, %r11
    movsd   %xmm0, (%r8, %r11, 8)

    inc     %rdx
    jmp     .Ls1_middle
.Ls1_mid_done:

    inc     %rax
    jmp     .Ls1_outer
.Ls1_done:

    /*
     * Step 2: D = tmp * C + beta * D
     */
    xor     %rax, %rax            /* i */
.Ls2_outer:
    cmp     %rax, %r14
    jge     .Ls2_done

    xor     %rdx, %rdx            /* l */
.Ls2_middle:
    cmp     %rdx, %r13
    jge     .Ls2_mid_done

    xorpd   %xmm0, %xmm0
    xor     %r10, %r10            /* j */
.Ls2_inner:
    cmp     %r10, %r15
    jge     .Ls2_in_done

    /* tmp[i][j] = tmp[i*nj + j] */
    mov     %r15, %r11
    imul    %rax, %r11
    add     %r10, %r11
    movsd   (%r8, %r11, 8), %xmm2

    /* C[j][l] = C[j*nl + l] */
    mov     0(%rsp), %r11         /* C ptr */
    mov     %r13, %r10
    imul    %r11, %r10
    add     %rdx, %r10
    movsd   (%r11, %r10, 8), %xmm3

    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    inc     %r10
    jmp     .Ls2_inner
.Ls2_in_done:

    /* beta * D[i][l] */
    mov     8(%rsp), %r11         /* D ptr */
    mov     %r13, %r10
    imul    %rax, %r10
    add     %rdx, %r10
    movsd   (%r11, %r10, 8), %xmm2

    movsd   24(%rsp), %xmm3       /* beta */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    movsd   %xmm0, (%r11, %r10, 8)

    inc     %rdx
    jmp     .Ls2_middle
.Ls2_mid_done:

    inc     %rax
    jmp     .Ls2_outer
.Ls2_done:

    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .section .note.GNU-stack,"",@progbits
