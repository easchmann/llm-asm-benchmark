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
    
    movq    80(%rsp), %rbx        /* B ptr -> rbx */
    movq    88(%rsp), %r11       /* C ptr -> r11 (temporary, will store to stack) */
    movq    96(%rsp), %r12       /* D ptr -> r12 (overwrite nk, we're done with it) */
    movsd   %xmm0, 16(%rsp)       /* alpha at [rsp+16] */
    movsd   %xmm1, 24(%rsp)       /* beta at [rsp+24] */
    
    /* Store C ptr to [rsp+0], D ptr to [rsp+8] */
    movq    %r11, 0(%rsp)         /* C ptr at [rsp+0] */
    movq    %r12, 8(%rsp)         /* D ptr at [rsp+8] */
    
    /* Now:
       r14 = ni
       r15 = nj
       r12 = D ptr (we overwrote nk, but we don't need nk in step 1)
       r13 = nl
       rbx = B
       r8  = tmp
       r9  = A
       [rsp+0] = C
       [rsp+8] = D
       [rsp+16] = alpha
       [rsp+24] = beta
       
       Wait, we need nk for step 1. Let me fix this.
    */
    
    /* Actually, let me redo the register allocation properly */
    
    /* Let me restart with cleaner register allocation */
    /* 
       ni -> r14
       nj -> r15  
       nk -> r12
       nl -> r13
       B  -> rbx
       tmp -> r8
       A  -> r9
       C  -> [rsp+0]
       D  -> [rsp+8]
       alpha -> [rsp+16]
       beta  -> [rsp+24]
    */
    
    /* But we overwrote r12 with D. Let me fix by using a different approach. */
    
    /* Let me reload nk */
    /* Actually, I should have been more careful. Let me redo this section. */
    
    /* The current state is messy. Let me start fresh with the register setup. */
    
    /* Clear the current mess and redo */
    mov     %rdx, %r12            /* restore nk -> r12 */
    
    /* Now store C and D pointers properly */
    /* We need to reload C and D from the stack since we used r11 and r12 */
    
    /* Actually this is getting complicated. Let me just use stack slots for everything 
       and reload into registers as needed in the loops. */
    
    /* Let me take a simpler approach: store all pointers in stack slots and use
       general purpose registers only for loop counters. */
    
    /* Stack layout:
       [rsp+0]  = C ptr
       [rsp+8]  = D ptr  
       [rsp+16] = alpha
       [rsp+24] = beta
       [rsp+32] is not used (we only allocated 32 bytes)
       
       But we need more space. Let me allocate more.
    */
    
    /* Actually, let me just fix the original approach with the correct instruction sizes */
    
    /* The error was using movq with 32-bit stack offsets. Let me use mov instead 
       and make sure the sizes match. */
    
    /* Let me rewrite this cleanly: */
    
    /* Pop everything and start over with a cleaner implementation */
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    
    /* Restart with clean state */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp             /* 64 bytes for local vars */
    
    /* 
       Registers:
       r14 = ni
       r15 = nj
       r12 = nk
       r13 = nl
       rbx = B ptr
       r8  = tmp ptr (from args)
       r9  = A ptr (from args)
       
       Stack locals (offset from rsp):
       [rsp+0]  = C ptr
       [rsp+8]  = D ptr
       [rsp+16] = alpha
       [rsp+24] = beta
    */
    
    mov     %rdi, %r14            /* ni */
    mov     %rsi, %r15            /* nj */
    mov     %rdx, %r12            /* nk */
    mov     %rcx, %r13            /* nl */
    
    /* 
       After 5 pushes (40 bytes) and sub $64, total 104 bytes from orig rsp.
       [orig_rsp+8]  = [rsp+104+8] = [rsp+112] = B
       [orig_rsp+16] = [rsp+104+16] = [rsp+120] = C  
       [orig_rsp+24] = [rsp+104+24] = [rsp+128] = D
       
       Wait, that's not right. Let me recalculate.
       
       Orig rsp is at the top.
       After push %rbx:  rsp -= 8
       After push %r12: rsp -= 8
       After push %r13: rsp -= 8
       After push %r14: rsp -= 8
       After push %r15: rsp -= 8
       After sub $64:   rsp -= 64
       
       Total: rsp = orig_rsp - 40 - 64 = orig_rsp - 104
       
       So orig_rsp + 8 = rsp + 112
       orig_rsp + 16 = rsp + 120
       orig_rsp + 24 = rsp + 128
    */
    
    movq    112(%rsp), %rbx       /* B ptr */
    movq    120(%rsp), 0(%rsp)    /* C ptr */
    movq    128(%rsp), 8(%rsp)    /* D ptr */
    movsd   %xmm0, 16(%rsp)       /* alpha */
    movsd   %xmm1, 24(%rsp)       /* beta */
    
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
    xor     %rax, %rax            /* i = 0 */
.Ls1_outer:
    cmp     %r14, %rax
    jge     .Ls1_done

    xor     %rdx, %rdx            /* j = 0 */
.Ls1_middle:
    cmp     %r15, %rdx
    jge     .Ls1_mid_done

    xorpd   %xmm0, %xmm0          /* sum = 0.0 */
    xor     %r10, %r10            /* k = 0 */
.Ls1_inner:
    cmp     %r12, %r10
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

    /* multiply by alpha */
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
    xor     %rax, %rax            /* i = 0 */
.Ls2_outer:
    cmp     %r14, %rax
    jge     .Ls2_done

    xor     %rdx, %rdx            /* l = 0 */
.Ls2_middle:
    cmp     %r13, %rdx
    jge     .Ls2_mid_done

    xorpd   %xmm0, %xmm0          /* sum = 0.0 */
    xor     %r10, %r10            /* j = 0 */
.Ls2_inner:
    cmp     %r15, %r10
    jge     .Ls2_in_done

    /* tmp[i][j] = tmp[i*nj + j] */
    mov     %r15, %r11
    imul    %rax, %r11
    add     %r10, %r11
    movsd   (%r8, %r11, 8), %xmm2

    /* C[j][l] = C[j*nl + l] */
    movq    0(%rsp), %r11         /* C ptr */
    mov     %r13, %rcx
    imul    %r10, %rcx
    add     %rdx, %rcx
    movsd   (%r11, %rcx, 8), %xmm3

    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    inc     %r10
    jmp     .Ls2_inner
.Ls2_in_done:

    /* beta * D[i][l] */
    movq    8(%rsp), %r12         /* D ptr */
    mov     %r13, %rcx
    imul    %rax, %rcx
    add     %rdx, %rcx
    movsd   (%r12, %rcx, 8), %xmm2

    movsd   24(%rsp), %xmm3       /* beta */
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    movsd   %xmm0, (%r12, %rcx, 8)

    inc     %rdx
    jmp     .Ls2_middle
.Ls2_mid_done:

    inc     %rax
    jmp     .Ls2_outer
.Ls2_done:

    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .section .note.GNU-stack,"",@progbits
