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

    /* System V calling convention:
       1st: rdi = ni
       2nd: rsi = nj
       3rd: rdx = nk
       4th: rcx = nl
       5th: xmm0 = alpha
       6th: xmm1 = beta
       7th: r8 = tmp
       8th: r9 = A
       9th: [orig_rsp+8] = B
       10th: [orig_rsp+16] = C
       11th: [orig_rsp+24] = D
       
       After 5 pushes (40 bytes) and sub $32, total 72 bytes offset from orig rsp.
       So [orig_rsp+8] is at [rsp+80], [orig_rsp+16] at [rsp+88], [orig_rsp+24] at [rsp+96].
    */
    
    /* Save B, C, D pointers and alpha, beta to local stack slots */
    /* Current rsp: after sub $32 */
    /* Local vars at [rsp+0] through [rsp+31] */
    
    mov     80(%rsp), %rbx        /* B ptr -> rbx */
    mov     88(%rsp), 0(%rsp)     /* C ptr at [rsp+0] */
    mov     96(%rsp), 8(%rsp)     /* D ptr at [rsp+8] */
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
    mov     0(%rsp), %r11         /* C ptr into r11 */
    mov     %r13, %rax
    imul    %r10, %rax
    add     %rdx, %rax
    movsd   (%r11, %rax, 8), %xmm3

    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    inc     %r10
    jmp     .Ls2_inner
.Ls2_in_done:

    /* beta * D[i][l] */
    mov     8(%rsp), %r11         /* D ptr into r11 */
    mov     %r13, %rax
    imul    %rax, %rax
    /* Wait, that's wrong. D[i][l] = D[i*nl + l] */
    /* r13 = nl, rax = i (which is in %rax from outer loop), rdx = l */
    mov     %r13, %r11
    imul    %rax, %r11
    add     %rdx, %r11
    mov     8(%rsp), %r12         /* D ptr */
    movsd   (%r12, %r11, 8), %xmm2

    movsd   24(%rsp), %xmm3       /* beta */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    movsd   %xmm0, (%r12, %r11, 8)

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
