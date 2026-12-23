/* x86-64 assembly implementation of gesummv */
/* void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y) */
/* System V AMD64 ABI */

    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    /* Argument mapping:
     * RDI: n
     * RSI: alpha
     * RDX: beta
     * RCX: A
     * R8:  B
     * R9:  tmp
     * [RSP+8]: x
     * [RSP+16]: y
     */

    /* Push callee-saved registers: RBX, RBP, R12, R13, R14, R15 */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load x and y from stack */
    /* After 6 pushes, RSP has moved down by 48 bytes.
     * Original RSP is now at RSP+48.
     * x was at original [RSP+8] -> now at [RSP+56]
     * y was at original [RSP+16] -> now at [RSP+64]
     */
    movq    56(%rsp), %r13   /* x pointer */
    movq    64(%rsp), %rbp   /* y pointer */

    /* Setup pointers and constants */
    movq    %rcx, %r12       /* r12 = base of A */
    movq    %r8,  %r14       /* r14 = base of B */
    
    /* r10 will be used for current A row pointer (scratch) */
    /* r11 will be used for current B row pointer (scratch) */
    /* rbx will be used for current x pointer in inner loop */
    
    /* Precompute stride n*8 */
    movq    %rdi, %r15
    movq    %rdi, %rax
    shlq    $3, %rax          /* rax = n * 8 */
    movq    %rax, %r10        /* r10 = stride */

    /* Broadcast alpha and beta */
    /* RSI holds alpha (scalar double) */
    /* RDX holds beta (scalar double) */
    /* We need them as vector constants or scalar for final computation */
    /* Let's keep them in scalar form for the final multiply, 
       or broadcast to YMM if we were doing vector dot product result scaling.
       Since we extract scalar dot product, scalar mul is fine.
    */
    /* However, it is faster to broadcast once if we reuse. 
       But we only use them once per row.
       Let's just use them as scalars from RSI and RDX? 
       RSI and RDX are volatile after prologue? 
       In SysV, caller-saved registers can be overwritten.
       RSI and RDX are caller-saved.
       We can use them.
       But we also need pointers.
       Let's store alpha and beta in memory or dedicated registers?
       Actually, we can just use RSI and RDX as scalar values for the final step,
       provided we don't clobber them.
       Wait, RSI and RDX are source registers for the input.
       We can reuse them as scratch if we are careful.
       Let's move them to callee-saved registers to be safe?
       No, we can just use XMM registers for the constants.
       vmovsd (%rsi), %xmm0 ? No, RSI is a register holding the value.
       The value of alpha is in the low 64 bits of RSI.
       We can broadcast from memory? No, it's in a register.
       We can move RSI to a YMM register.
       vinsertf128 or vbroadcastsd? 
       vbroadcastsd requires memory.
       We can do:
       vmovsd %rsi, %xmm0  (Is this valid? vmovsd r64, xmm? No, vmovsd m64, xmm or xmm, xmm)
       Actually, `vmovsd %rsi, %xmm0` is not valid. 
       We need `movsd %rsi, %xmm0`? No, `movsd` takes memory.
       We can use `vmovapd %rsi, %xmm0`? No.
       
       Let's check how to move a 64-bit register containing a double to an XMM register.
       `vmovq %rsi, %xmm0` moves the 64-bit integer to the low 64 bits of XMM0.
       This works for doubles.
       
       So:
       vmovq %rsi, %xmm0   /* xmm0 = alpha */
       vmovq %rdx, %xmm1   /* xmm1 = beta */
       
       We will broadcast these to YMM registers when needed? 
       Or just use scalar multiplies at the end.
       Scalar multiplies are fine.
    */
    vmovq   %rsi, %xmm0     /* xmm0 = alpha */
    vmovq   %rdx, %xmm1     /* xmm1 = beta */

    /* Outer loop setup */
    /* RDI = n (count) */
    /* We iterate n times */
    /* If n is 0, return. But n>=1. */

outer_loop:
    /* Inner loop setup */
    /* Current row pointers */
    movq    %r12, %rcx      /* rcx = A + i*n */
    movq    %r14, %r8       /* r8  = B + i*n */
    
    /* x pointer for inner loop */
    movq    %r13, %rbx      /* rbx = x */
    
    /* Accumulators */
    vxorps  %ymm2, %ymm2    /* acc_A = 0 */
    vxorps  %ymm3, %ymm3    /* acc_B = 0 */
    
    /* Scalar accumulators for remainder */
    vxorps  %xmm4, %xmm4    /* sc_A = 0 */
    vxorps  %xmm5, %xmm5    /* sc_B = 0 */
    
    /* Inner loop counter */
    movq    %rdi, %rdx      /* rdx = n */
    
    /* Vectorized inner loop */
    /* Process 4 elements at a time */
    cmpq    $4, %rdx
    jb      .Linner_remainder
    
inner_loop_vec:
    /* Load 4 doubles from x */
    vmovupd %ymm6, 0(%rbx)  /* ymm6 = x[0..3] */
    
    /* Load 4 doubles from A */
    vmovupd %ymm7, 0(%rcx)  /* ymm7 = A[i][0..3] */
    vmulpd  %ymm6, %ymm7    /* ymm7 = A*x */
    vaddpd  %ymm7, %ymm2    /* acc_A += A*x */
    
    /* Load 4 doubles from B */
    vmovupd %ymm8, 0(%r8)   /* ymm8 = B[i][0..3] */
    vmulpd  %ymm6, %ymm8    /* ymm8 = B*x */
    vaddpd  %ymm8, %ymm3    /* acc_B += B*x */
    
    /* Advance pointers */
    addq    $32, %rbx
    addq    $32, %rcx
    addq    $32, %r8
    
    /* Decrement counter by 4 */
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Linner_loop_vec
    
.Linner_remainder:
    /* Scalar remainder loop */
    testq   %rdx, %rdx
    je      .Lcombine
    
.Linner_scalar_loop:
    /* Load 1 double from x */
    vmovsd  %xmm9, 0(%rbx)
    
    /* Load 1 double from A */
    vmovsd  %xmm10, 0(%rcx)
    vmulsd  %xmm9, %xmm10
    vaddsd  %xmm10, %xmm4
    
    /* Load 1 double from B */
    vmovsd  %xmm11, 0(%r8)
    vmulsd  %xmm9, %xmm11
    vaddsd  %xmm11, %xmm5
    
    /* Advance pointers */
    addq    $8, %rbx
    addq    $8, %rcx
    addq    $8, %r8
    
    subq    $1, %rdx
    jne     .Linner_scalar_loop

.Lcombine:
    /* Horizontal sum of ymm2 (acc_A) */
    /* ymm2 = [a0, a1, a2, a3] */
    vshufpd $0x4E, %ymm2, %ymm6 /* ymm6 = [a1, a0, a3, a2] ? No, 0x4E swaps halves? */
    /* Let's verify VSHUFPD immediate 0x4E (10 01 11 10) */
    /* Dst[0] = Src[1] (bits 1-0: 10 -> index 2? No. */
    /* VSHUFPD imm8: 
       0: Dst[0]=Src[0], Dst[1]=Src[1], Dst[2]=Src[2], Dst[3]=Src[3]
       1: Dst[0]=Src[1], ...
       0x4E = 10 01 11 10
       Bits 0-1 (for Dst[0]): 10 (2) -> Src[2]
       Bits 2-3 (for Dst[1]): 11 (3) -> Src[3]
       Bits 4-5 (for Dst[2]): 01 (1) -> Src[1]
       Bits 6-7 (for Dst[3]): 10 (2) -> Src[2]
       So Dst = [Src[2], Src[3], Src[1], Src[2]]? This is not a simple half swap.
       
       Let's use a reliable horizontal sum method.
       Method:
       1. VADDPD ymm6, ymm2, VSHUFPD(ymm2, 0x1B) ? 
       
       Let's just extract and add. It's safer and only happens once per row.
       VMOVQ %rax, %ymm2     /* rax = a0 */
       /* Get a1: */
       VPSHUFD $0x49, %ymm6, %ymm2 /* Move a1 to lane 0? 
          0x49 = 01 00 10 01
          Dst[0] = Src[1] (bits 0-1: 01) -> a1.
          So VPSHUFD $0x49, ymm6, ymm2 moves a1 to lane 0 of ymm2.
          Then VMOVQ to rbx.
       */
       
       /* Let's do it with 4 extracts to be absolutely clear and avoid immediate errors. */
       vmovq   %rax, %ymm2   /* rax = a0 */
       
       vshufpd $0x11, %ymm2, %ymm6 /* 0x11 = 00 01 00 01. Dst[0]=Src[1]. 
                                      0x11: bits 0-1: 01 -> index 1. 
                                      So a1 is moved to lane 0. */
       vmovq   %rbx, %ymm6   /* rbx = a1 */
       
       vshufpd $0x20, %ymm2, %ymm6 /* 0x20 = 00 00 10 00. Dst[0]=Src[2]. 
                                      a2 is moved to lane 0. */
       vmovq   %rcx, %ymm6   /* rcx = a2 */
       
       vshufpd $0x30, %ymm2, %ymm6 /* 0x30 = 00 00 11 00. Dst[0]=Src[3]. 
                                      a3 is moved to lane 0. */
       vmovq   %r8,  %ymm6   /* r8  = a3 */
       
       /* Sum a0+a1+a2+a3 in rax */
       /* rax (a0), rbx (a1), rcx (a2), r8 (a3) */
       vaddsd  %rbx, %rax    /* rax = a0+a1 */
       vaddsd  %rcx, %rax    /* rax = a0+a1+a2 */
       vaddsd  %r8,  %rax    /* rax = a0+a1+a2+a3 */
       
       /* Convert rax (int representation of double) to xmm for arithmetic */
       /* Wait, vaddsd operates on XMM registers. 
          I used vmovq to move 64-bit data to GPRs. 
          I need to move them back or use XMMs directly for addition. */
       
       /* Better approach: Keep sums in XMMs. */
       
    /* Redo Combine Logic using XMMs */
    /* Clear previous scratch */
    
    /* Sum acc_A (ymm2) */
    vshufpd $0x49, %ymm2, %ymm6   /* ymm6 lane 0 = a1 */
    vaddpd  %ymm6, %ymm2          /* ymm2 = [a0+a1, a1+a0, a2, a3] ? 
                                     No, VADDPD adds element-wise.
                                     ymm2 = [a0, a1, a2, a3]
                                     ymm6 = [a1, ?, ?, ?]
                                     Result = [a0+a1, a1+?, a2+?, a3+?]
                                     We only care about lane 0. */
                                     
    vshufpd $0x88, %ymm2, %ymm6   /* 0x88 = 00 00 10 00. Dst[0]=Src[2]. 
                                     ymm2 is now [a0+a1, a1+?, ...]
                                     We want to add a2 to lane 0.
                                     So we need ymm6 to have a2 in lane 0.
                                     ymm2 current lane 2 is a2 (unchanged? 
                                     Wait, VSHUFPD source is ymm2.
                                     ymm2 before shuffle: [a0+a1, a1+a1(a1), a2, a3]
                                     Lane 2 is a2.
                                     So VSHUFPD $0x88, %ymm2, %ymm6 puts a2 in ymm6 lane 0. */
    vaddpd  %ymm6, %ymm2          /* ymm2 lane 0 = (a0+a1)+a2 */
    
    vshufpd $0xC0, %ymm2, %ymm6   /* 0xC0 = 00 00 11 00. Dst[0]=Src[3]. 
                                     ymm2 lane 3 is a3.
                                     So ymm6 lane 0 = a3. */
    vaddpd  %ymm6, %ymm2          /* ymm2 lane 0 = (a0+a1+a2)+a3 = Sum_A */
    
    /* Store Sum_A in scalar accumulator (xmm4 was used for sc_A, let's use it) */
    /* But we need to add scalar remainder sc_A (xmm4) to Sum_A (ymm2 lane 0). */
    vmovsd  %xmm4, %ymm6          /* Move sc_A to ymm6 (low 64 bits) */
    vaddpd  %ymm6, %ymm2          /* ymm2 lane 0 = Sum_A + sc_A */
    
    /* Now ymm2 lane 0 is Total_A = alpha * (A.x) */
    
    /* Same for acc_B (ymm3) */
    vshufpd $0x49, %ymm3, %ymm6   /* a1 */
    vaddpd  %ymm6, %ymm3
    vshufpd $0x88, %ymm3, %ymm6   /* a2 */
    vaddpd  %ymm6, %ymm3
    vshufpd $0xC0, %ymm3, %ymm6   /* a3 */
    vaddpd  %ymm6, %ymm3
    vmovsd  %xmm5, %ymm6          /* sc_B */
    vaddpd  %ymm6, %ymm3          /* ymm3 lane 0 = Total_B */
    
    /* Calculate y[i] = alpha * Total_A + beta * Total_B */
    /* ymm2 lane 0 = Total_A */
    /* ymm3 lane 0 = Total_B */
    
    vmulsd  %xmm0, %ymm2          /* ymm2 lane 0 = alpha * Total_A */
    vmulsd  %xmm1, %ymm3          /* ymm3 lane 0 = beta * Total_B */
    vaddsd  %ymm3, %ymm2          /* ymm2 lane 0 = alpha*Total_A + beta*Total_B */
    
    /* Store result to y[i] */
    vmovsd  %ymm2, (%rbp)
    
    /* Update pointers for next row */
    addq    %r10, %r12            /* A += n*8 */
    addq    %r10, %r14            /* B += n*8 */
    addq    $8, %rbp              /* y += 8 */
    
    /* Decrement outer loop counter */
    decq    %rdi
    jne     .Louter_loop

    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
