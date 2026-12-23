/*
 * mm2: D = alpha * A * B * C + beta * D
 *
 * A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl (in/out), tmp: ni x nj
 * All row-major, double precision.
 *
 * System V x86-64 calling convention:
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   rcx = nl
 *   r8  = alpha
 *   r9  = beta
 *   [rsp+8]  = tmp
 *   [rsp+16] = A
 *   [rsp+24] = B
 *   [rsp+32] = C
 *   [rsp+40] = D
 *
 * We compute:
 *   Step 1: tmp = alpha * (A * B)   [ni x nj]
 *   Step 2: D = tmp * C + beta * D  [ni x nl]
 *
 * Using SSE2 (or AVX) for double-precision multiply-add.
 */

    .globl mm2
    .text

mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r8
    push    %r9

    /* Load 64-bit stack args */
    mov     (%rbp+8+8), %r12      /* tmp ptr at [rbp+16] */
    mov     (%rbp+8+16), %r13     /* A ptr at [rbp+24] */
    mov     (%rbp+8+24), %r14     /* B ptr at [rbp+32] */
    mov     (%rbp+8+32), %r15     /* C ptr at [rbp+40] */
    mov     (%rbp+8+40), %rbx     /* D ptr at [rbp+48] */

    /* Register assignments for loop counters and data */
    /* rdi = ni, rsi = nj, rdx = nk, rcx = nl */
    /* r8, r9 saved above */

    /* Reload alpha and beta from saved slots */
    /* alpha was in r8, beta was in r9; they are saved on stack */
    /* We'll reload them */

    /* Set up: we need to be careful. Let me re-plan. */
    /* Actually let me redo the register plan more carefully. */

    /* Let me restart with a cleaner approach. */
    /* Pop everything back and redo. */
    pop     %r9
    pop     %r8
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp

    /* Reload stack args */
    mov     8(%rsp), %r12         /* tmp */
    mov     16(%rsp), %r13        /* A */
    mov     24(%rsp), %r14        /* B */
    mov     32(%rsp), %r15        /* C */
    mov     40(%rsp), %rbx        /* D */

    /* Now:
       rdi = ni
       rsi = nj
       rdx = nk
       rcx = nl
       r8  = alpha
       r9  = beta
       r12 = tmp
       r13 = A
       r14 = B
       r15 = C
       rbx = D
    */

    /* We need callee-saved regs for loops. Let's save rbx, r12-r15 already used.
       Actually r12-r15 are callee-saved, so we must save/restore them.
       Let's save them now. */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Save alpha and beta too since we might clobber */
    push    %r8
    push    %r9

    /* Now we have space. Let me define:
       rdi = ni
       rsi = nj
       rdx = nk
       rcx = nl
       [rsp+0] = D (rbx)
       [rsp+8] = C (r15)
       [rsp+16] = B (r14)
       [rsp+24] = A (r13)
       [rsp+32] = tmp (r12)
       [rsp+40] = beta (r9)
       [rsp+48] = alpha (r8)
    */

    /* Reload values into convenient registers */
    mov     48(%rsp), %rax        /* alpha */
    mov     40(%rsp), %xmm0       /* beta as double */
    /* Wait, r9 is a GPR holding a double? No! In x86-64, floating point args 
       are passed in XMM registers. So alpha and beta are in xmm0 and xmm1 
       (or similar) per System V. Let me re-examine.
    */

    /* Actually, the System V ABI passes the first 8 integer args in rdi, rsi, rdx, rcx, r8, r9, and then stack. 
       But for floating point: the first 8 FP args go in xmm0-xmm7. 
       The function signature is:
       void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
       
       Integer args: ni (rdi), nj (rsi), nk (rdx), nl (rcx)
       FP args: alpha (xmm0), beta (xmm1)
       Then remaining: tmp (r8), A (r9), B ([rsp+8]), C ([rsp+16]), D ([rsp+24])
       
       Wait, let me recount. After 4 integer + 2 FP, we have 5 more pointer args: tmp, A, B, C, D.
       In System V, after the registers are used, additional args go on the stack in reverse order... 
       actually in order of declaration. Let me look up: args are pushed right-to-left, so D is at [rsp+8], C at [rsp+16], B at [rsp+24], A at [rsp+32], tmp at [rsp+40]? 
       No wait. The caller pushes args in reverse order, so the last argument is at the lowest address. 
       Actually in x86-64, arguments are passed left to right in registers, then remaining on stack. 
       The stack layout for remaining args (from [rsp+8] going up): 
       Actually I need to be more careful.
       
       For: mm2(ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D)
       - ni -> rdi
       - nj -> rsi  
       - nk -> rdx
       - nl -> rcx
       - alpha -> xmm0
       - beta -> xmm1
       - tmp -> r8
       - A -> r9
       - B -> [rsp+8] (first stack arg)
       - C -> [rsp+16]
       - D -> [rsp+24]
       
       Wait, that's only 3 stack args if 6 are in registers (4 int + 2 fp) and 2 more ptrs in r8, r9. 
       Total args: 4 int + 2 fp + 5 ptr = 11 args.
       Register-passed: 4 int (rdi,rsi,rdx,rcx) + 2 fp (xmm0,xmm1) + 2 ptr (r8,r9) = 8 register args.
       Stack args: 3 remaining: B, C, D.
       On stack: B at [rsp+8], C at [rsp+16], D at [rsp+24].
    */

    /* OK so let me redo this properly. */
    pop     %r9
    pop     %r8
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx

    /* Now the correct argument layout:
       rdi = ni
       rsi = nj
       rdx = nk
       rcx = nl
       xmm0 = alpha
       xmm1 = beta
       r8 = tmp
       r9 = A
       [rsp+8] = B
       [rsp+16] = C
       [rsp+24] = D
    */

    /* Save callee-saved: rbx, r12, r13, r14, r15 */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Load pointer args */
    mov     8(%rsp), %r12         /* B */
    mov     16(%rsp), %r13        /* C */
    mov     24(%rsp), %rbx        /* D */

    /* So now:
       rdi = ni
       rsi = nj
       rdx = nk
       rcx = nl
       xmm0 = alpha
       xmm1 = beta
       r8 = tmp
       r9 = A
       r12 = B
       r13 = C
       rbx = D
    */

    /* Save alpha and beta to memory since we may overwrite xmm0/xmm1 */
    /* We'll store them in a local area */
    /* Actually let's just be careful with xmm registers. */
    /* Let me save alpha and beta to stack */
    sub     $32, %rsp
    movsd   %xmm0, 0(%rsp)        /* save alpha */
    movsd   %xmm1, 8(%rsp)        /* save beta */

    /* Now:
       rdi = ni
       rsi = nj
       rdx = nk
       rcx = nl
       [rsp+0] = alpha
       [rsp+8] = beta
       r8 = tmp
       r9 = A
       r12 = B
       r13 = C
       rbx = D
    */

    /* 
     * Step 1: tmp = alpha * (A * B)
     * For each i in [0, ni), j in [0, nj):
     *   tmp[i][j] = 0
     *   for k in [0, nk):
     *     tmp[i][j] += A[i][k] * B[k][j]
     *   tmp[i][j] *= alpha
     */

    /* Let's use loop variables:
       %rcx for i (ni iterations)  -- wait, rcx = nl, we need to save it
       Let me reassign.
    */

    /* Save loop counter values we need */
    mov     %rdi, %r14            /* r14 = ni */
    mov     %rsi, %r15            /* r15 = nj */
    mov     %rdx, %r11            /* r11 = nk */ -- wait, r11 is caller-saved, that's fine
    /* Actually let me use r12, r13, r14, r15 for dimensions but they're already used for B, C, D... 
       Let me reconsider register usage.
    */

    /* Let me redo register assignments:
       We need to preserve: rdi, rsi, rdx, rcx (though we can clobber them if we save/restore)
       Callee-saved we must restore: rbx, r12, r13, r14, r15
       
       Plan:
       - Save ni, nj, nk, nl to callee-saved or stack
       - Use scratch registers for loops
    */

    /* Let me just save everything we need to stack and use general registers freely */
    /* Current state:
       rdi=ni, rsi=nj, rdx=nk, rcx=nl
       r8=tmp, r9=A, r12=B, r13=C, rbx=D
       [rsp+0]=alpha, [rsp+8]=beta
    */

    /* Save dimensions to callee-saved regs (we'll restore them at the end) */
    mov     %rdi, %r14            /* r14 = ni */
    mov     %rsi, %r15            /* r15 = nj */
    mov     %rdx, %r12            /* r12 = nk */
    mov     %rcx, %r13            /* r13 = nl */
    
    /* But r12 and r13 held B and C! Let me fix: save B and C to stack too. */
    /* Actually r12=B, r13=C currently. Let me save them to stack first. */
    
    /* I'm getting confused. Let me start fresh with a clean register plan. */
    
    /* Clean restart: */
    add     $32, %rsp             /* undo the sub $32 */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    
    /* State now:
       rdi=ni, rsi=nj, rdx=nk, rcx=nl
       xmm0=alpha, xmm1=beta
       r8=tmp, r9=A
       [rsp+8]=B, [rsp+16]=C, [rsp+24]=D
    */
    
    /* Load B, C, D into registers and save to stack */
    mov     8(%rsp), %rbx         /* rbx = B */
    mov     16(%rsp), %r12        /* r12 = C */
    mov     24(%rsp), %r13        /* r13 = D */
    
    /* Now save all pointers and dimensions to callee-saved / stack */
    /* Callee-saved: rbx, r12, r13, r14, r15 */
    /* Let's use: */
    /* r14 = ni */
    /* r15 = nj */
    /* Need to save nk and nl too. Use r12, r13? But r12=C, r13=D. */
    /* Let me save C and D to stack, then reuse r12, r13 for dimensions. */
    
    sub     $48, %rsp
    mov     %rcx, (%rsp)          /* save nl */
    mov     %rdx, 8(%rsp)         /* save nk */
    mov     %r12, 16(%rsp)        /* save C ptr */
    mov     %r13, 24(%rsp)        /* save D ptr */
    movsd   %xmm0, 32(%rsp)       /* save alpha */
    movsd   %xmm1, 40(%rsp)       /* save beta */
    
    /* Now assign:
       r14 = ni
       r15 = nj
       r12 = nk
       r13 = nl
       rbx = B
       r8 = tmp
       r9 = A
       C = [rsp+16]
       D = [rsp+24]
       alpha = [rsp+32]
       beta = [rsp+40]
       nl = [rsp+0]
       nk = [rsp+8]
    */
    
    mov     %rdi, %r14            /* r14 = ni */
    mov     %rsi, %r15            /* r15 = nj */
    mov     %rdx, %r12            /* r12 = nk */
    mov     %rcx, %r13            /* r13 = nl */
    
    /* Step 1: Compute tmp = alpha * (A * B)
       tmp is r8, A is r9, B is rbx
       ni = r14, nj = r15, nk = r12
    */
    
    /* Outer loop: i = 0 to ni-1 */
    xor     %rax, %rax            /* rax = i */
.Louter1:
    cmp     %rax, %r14
    jge     .Lend_outer1
    
    /* Middle loop: j = 0 to nj-1 */
    xor     %rdx, %rdx            /* rdx = j */
.Lmiddle1:
    cmp     %rdx, %r15
    jge     .Lend_middle1
    
    /* Inner loop: accumulate sum = sum + A[i][k] * B[k][j] for k=0..nk-1 */
    xorpd   %xmm0, %xmm0          /* sum = 0.0 */
    xor     %rcx, %rcx            /* rcx = k */
.Linner1:
    cmp     %rcx, %r12
    jge     .Lend_inner1
    
    /* Load A[i][k] = A + i*nk + k */
    /* Compute index: i*nk + k */
    mov     %r12, %r11
    imul    %r14, %r11            /* r11 = i * nk */
    add     %rcx, %r11            /* r11 = i*nk + k */
    movsd   (%r9,%r11,8), %xmm2   /* xmm2 = A[i][k] */
    
    /* Load B[k][j] = B + k*nj + j */
    /* Compute index: k*nj + j */
    mov     %r15, %r10
    imul    %rcx, %r10            /* r10 = k * nj */
    add     %rdx, %r10            /* r10 = k*nj + j */
    movsd   (%rbx,%r10,8), %xmm3  /* xmm3 = B[k][j] */
    
    /* sum += A[i][k] * B[k][j] */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    
    inc     %rcx
    jmp     .Linner1
.Lend_inner1:
    
    /* Multiply by alpha and store to tmp[i][j] */
    movsd   32(%rsp), %xmm1       /* alpha */
    mulsd   %xmm1, %xmm0
    /* Store to tmp[i][j] = tmp + i*nj + j */
    mov     %r15, %r11
    imul    %r14, %r11            /* r11 = i * nj */
    add     %rdx, %r11            /* r11 = i*nj + j */
    movsd   %xmm0, (%r8,%r11,8)
    
    inc     %rdx
    jmp     .Lmiddle1
.Lend_middle1:
    
    inc     %rax
    jmp     .Louter1
.Lend_outer1:
    
    /* Step 2: D = tmp * C + beta * D
       tmp is r8, C is [rsp+16], D is [rsp+24]
       ni = r14, nj = r15, nl = r13
    */
    
    /* Load C and D pointers */
    mov     16(%rsp), %r12        /* r12 = C */
    mov     24(%rsp), %r13        /* r13 = D */
    
    /* Outer loop: i = 0 to ni-1 */
    xor     %rax, %rax            /* rax = i */
.Louter2:
    cmp     %rax, %r14
    jge     .Lend_outer2
    
    /* Middle loop: l = 0 to nl-1 */
    xor     %rdx, %rdx            /* rdx = l */
.Lmiddle2:
    cmp     %rdx, %r13
    jge     .Lend_middle2
    
    /* Inner loop: j = 0 to nj-1
       D[i][l] = sum_{j} tmp[i][j] * C[j][l] + beta * D[i][l]
    */
    xorpd   %xmm0, %xmm0          /* sum = 0.0 */
    xor     %rcx, %rcx            /* rcx = j */
.Linner2:
    cmp     %rcx, %r15
    jge     .Lend_inner2
    
    /* Load tmp[i][j] = tmp + i*nj + j */
    mov     %r15, %r11
    imul    %r14, %r11            /* r11 = i * nj */
    add     %rcx, %r11            /* r11 = i*nj + j */
    movsd   (%r8,%r11,8), %xmm2   /* xmm2 = tmp[i][j] */
    
    /* Load C[j][l] = C + j*nl + l */
    /* Compute index: j*nl + l */
    mov     %r13, %r10
    imul    %rcx, %r10            /* r10 = j * nl */
    add     %rdx, %r10            /* r10 = j*nl + l */
    movsd   (%r12,%r10,8), %xmm3  /* xmm3 = C[j][l] */
    
    /* sum += tmp[i][j] * C[j][l] */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    
    inc     %rcx
    jmp     .Linner2
.Lend_inner2:
    
    /* Now add beta * D[i][l] */
    /* Load D[i][l] = D + i*nl + l */
    mov     %r13, %r11
    imul    %r14, %r11            /* r11 = i * nl */
    add     %rdx, %r11            /* r11 = i*nl + l */
    movsd   (%r13,%r11,8), %xmm2  /* xmm2 = D[i][l] */
    
    movsd   40(%rsp), %xmm3       /* beta */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    
    /* Store back to D[i][l] */
    movsd   %xmm0, (%r13,%r11,8)
    
    inc     %rdx
    jmp     .Lmiddle2
.Lend_middle2:
    
    inc     %rax
    jmp     .Louter2
.Lend_outer2:
    
    /* Cleanup */
    add     $48, %rsp
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .section .note.GNU-stack,"",@progbits
