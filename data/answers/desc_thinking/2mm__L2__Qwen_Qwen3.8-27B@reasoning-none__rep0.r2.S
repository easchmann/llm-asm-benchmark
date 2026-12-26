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
    /* A is in r9, tmp is in r8 */
    /* B is in [rsp+8+8] = [rsp+16]? No. Let me recalculate.
       After 5 pushes and sub $32, the original stack frame:
       [rsp+0] = 6th arg = tmp
       [rsp+8] = 7th arg = A
       [rsp+16] = 8th arg = B
       [rsp+24] = 9th arg = C
       [rsp+32] = 10th arg = D
       [rsp+40] = return address
       
       Wait, System V calling convention:
       Args 1-6 in registers: rdi, rsi, rdx, rcx, r8, r9
       Args 7+ on stack
       
       So:
       1: ni = rdi
       2: nj = rsi
       3: nk = rdx
       4: nl = rcx
       5: alpha = xmm0
       6: beta = xmm1
       7: tmp = r8
       8: A = r9
       9: B = [rsp+8]  (after sub $32, the original stack base shifted)
       10: C = [rsp+16]
       11: D = [rsp+24]
       
       But we pushed 5 registers (40 bytes) and subtracted 32, so total 72 bytes from original rsp.
       The original [rsp+0] is now at current [rsp+72].
       
       So:
       tmp = r8 (6th arg, still in r8)
       A = r9 (5th arg... wait no. Let me recount.
       
       System V:
       1st arg: rdi
       2nd arg: rsi
       3rd arg: rdx
       4th arg: rcx
       5th arg: r8
       6th arg: r9
       7th arg: stack [rbp+8] or [rsp+8] after entry
       
       So:
       ni = rdi (1st)
       nj = rsi (2nd)
       nk = rdx (3rd)
       nl = rcx (4th)
       alpha = xmm0 (5th)
       beta = xmm1 (6th)
       tmp = r8 (7th) -- NO! r8 is the 5th argument register
       
       Wait, I need to be more careful:
       Integer args: rdi, rsi, rdx, rcx, r8, r9
       So:
       1st: rdi
       2nd: rsi
       3rd: rdx
       4th: rcx
       5th: r8
       6th: r9
       
       The function signature is:
       void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
       
       So:
       1st: ni (long) -> rdi
       2nd: nj (long) -> rsi
       3rd: nk (long) -> rdx
       4th: nl (long) -> rcx
       5th: alpha (double) -> xmm0
       6th: beta (double) -> xmm1
       7th: tmp (double*) -> r8
       8th: A (const double*) -> r9
       9th: B (const double*) -> [original_rsp+8]
       10th: C (const double*) -> [original_rsp+16]
       11th: D (double*) -> [original_rsp+24]
       
       After push %rbx, %r12, %r13, %r14, %r15 and sub $32, %rsp, the offset from original rsp is 40+32=72.
       So [original_rsp+8] is at [current_rsp+80], [original_rsp+16] at [current_rsp+88], [original_rsp+24] at [current_rsp+96].
       
       Let me save them to local stack slots for clarity.
    */
    
    /* r14 = ni, r15 = nj, r12 = nk, r13 = nl are already set */
    /* r8 = tmp, r9 = A are in registers */
    
    /* Save B, C, D pointers and alpha, beta to local stack slots */
    /* Current rsp: after sub $32 */
    /* Local vars at [rsp+0] through [rsp+31] */
    
    mov     80(%rsp), %rbx        /* B ptr -> rbx */
    mov     88(%rsp), %r11        /* C ptr -> use r11 temporarily? No, let me use local slots */
    
    /* Let me just use local stack slots for C and D pointers */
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
    mov     0(%rsp), %r12         /* C ptr into r12 */
    mov     %r13, %r13
    imul    %r12, %r13
    add     %rdx, %r13
    movsd   (%r12, %r13, 8), %xmm3

    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    inc     %r10
    jmp     .Ls2_inner
.Ls2_in_done:

    /* beta * D[i][l] */
    mov     8(%rsp), %r12         /* D ptr into r12 */
    mov     %r13, %r13
    imul    %rax, %r13
    add     %rdx, %r13
    movsd   (%r12, %r13, 8), %xmm2

    movsd   24(%rsp), %xmm3       /* beta */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    movsd   %xmm0, (%r12, %r13, 8)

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
