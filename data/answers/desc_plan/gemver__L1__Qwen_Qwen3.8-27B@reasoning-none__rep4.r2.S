/* gemver.x86-64 Linux, System V calling convention */
/* Uses AVX/AVX2 instructions (YMM registers) */

.text
.globl gemver
.p2align 4
gemver:
    push   %rbp
    mov    %rsp, %rbp
    sub    $0x10, %rsp       /* align stack to 16 bytes for the 5 pushes below */
    
    /* Save callee-saved registers */
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    /* Map arguments to registers */
    /* %rdi = n, %rsi = alpha (xmm), %rdx = beta (xmm), %rcx = A, %r8 = u1, %r9 = v1 */
    /* Stack args: u2, v2, w, x, y, z */
    
    /* Register allocation:
       %r14 = n
       %rbx = A
       %r12 = u1
       %r13 = v1
       %r15 = u2
       %r11 = v2
       %r10 = w
       %r9  = x
       %r8  = y
       %rcx = z
       
       alpha is in %rsi (passed in xmm0? No, System V passes doubles in xmm0, xmm1)
       Wait, System V calling convention for x86-64:
       1st arg: rdi (n)
       2nd arg: rsi -> Actually, if it's a double, it's in xmm0.
       Let's check the ABI.
       "A function call in the System V AMD64 ABI uses the following register arguments:
        rdi, rsi, rdx, rcx, r8, r9"
        "If a function call requires more than six arguments, the extra arguments are placed on the stack."
        "Arguments are passed in integer registers or floating-point registers, depending on their type."
        
        So:
        n (long) -> rdi
        alpha (double) -> xmm0
        beta (double) -> xmm1
        A (double*) -> rdx
        u1 (const double*) -> rcx
        v1 (const double*) -> r8
        u2 (const double*) -> r9
        v2 (const double*) -> [stack 0]
        w (double*) -> [stack 8]
        x (double*) -> [stack 16]
        y (const double*) -> [stack 24]
        z (const double*) -> [stack 32]
        
    */
    
    /* Let's re-map based on correct ABI */
    mov    %rdi, %r14           /* r14 = n */
    movdqa %xmm0, -8(%rsp)     /* Store alpha (xmm0) */
    movdqa %xmm1, -16(%rsp)    /* Store beta (xmm1) */
    
    /* Pointers */
    mov    %rdx, %rbx           /* rbx = A */
    mov    %rcx, %r12           /* r12 = u1 */
    mov    %r8,  %r13           /* r13 = v1 */
    mov    %r9,  %r15           /* r15 = u2 */
    
    /* Load stack args */
    /* After push rbp, push rbx, push r12, push r13, push r14, push r15 (5 pushes)
       Original RSP was aligned to 16.
       After push rbp, RSP is 8 mod 16.
       After sub 16, RSP is 8 mod 16? No.
       Let's trace:
       Entry: RSP % 16 == 8 (because caller pushed return address).
       Push RBP: RSP -= 8. RSP % 16 == 0.
       Sub 16: RSP -= 16. RSP % 16 == 0.
       Push RBX: RSP -= 8. RSP % 16 == 8.
       Push R12: RSP -= 8. RSP % 16 == 0.
       Push R13: RSP -= 8. RSP % 16 == 8.
       Push R14: RSP -= 8. RSP % 16 == 0.
       Push R15: RSP -= 8. RSP % 16 == 8.
       
       So current RSP is 8 mod 16.
       The first stack argument (v2) is at RSP + 8.
       The second stack argument (w) is at RSP + 16.
       The third stack argument (x) is at RSP + 24.
       The fourth stack argument (y) is at RSP + 32.
       The fifth stack argument (z) is at RSP + 40.
       
       Let's verify with %rbp.
       RBP was saved at RSP_entry + 8? No.
       Entry: RSP points to return address.
       Push RBP: [RSP] = RBP_entry. RSP -= 8.
       So RBP_entry is at 8(RSP_current_after_push_rbp).
       
       Let's use RBP to find args.
       RBP points to saved RBP.
       Return address is at 8(RBP).
       First stack arg (v2) is at 16(RBP).
       Second stack arg (w) is at 24(RBP).
       Third stack arg (x) is at 32(RBP).
       Fourth stack arg (y) is at 40(RBP).
       Fifth stack arg (z) is at 48(RBP).
       
    */
    
    mov    16(%rbp), %r11      /* r11 = v2 */
    mov    24(%rbp), %r10      /* r10 = w */
    mov    32(%rbp), %r9       /* r9 = x */
    mov    40(%rbp), %r8       /* r8 = y */
    mov    48(%rbp), %rcx      /* rcx = z */

    /* ---------------- Phase 1: Update A ---------------- */
    /* for i = 0 to n-1 */
    /* for j = 0 to n-1 */
    /* A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
    
    test   %r14, %r14
    je     .p1_done
    
    mov    $0, %rax             /* i = 0 */
    
.p1_i_loop:
    cmp    %r14, %rax
    je     .p1_done
    
    /* Load u1[i], u2[i] */
    movsd  (%r12, %rax, 8), %xmm0
    movsd  (%r15, %rax, 8), %xmm1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1
    
    /* Compute A row start: A + i * n * 8 */
    mov    %rax, %rdx
    mul    %r14                 /* rdx:rax = i * n */
    shl    $3, %rdx             /* rdx = i * n * 8 */
    lea    (%rbx, %rdx), %rsi     /* rsi = A + i*n*8 */
    
    /* j loop */
    mov    $0, %rcx             /* j = 0 */
    
.p1_j_loop:
    mov    %r14, %rdx
    sub    %rcx, %rdx
    cmp    $4, %rdx
    jb     .p1_j_tail
    
    /* Vector 4 */
    vmovapd (%r13, %rcx, 8), %ymm2   /* v1[j..j+3] */
    vmovapd (%r11, %rcx, 8), %ymm3   /* v2[j..j+3] */
    
    vmulpd %ymm2, %ymm0, %ymm4       /* u1[i] * v1[j..] */
    vmulpd %ymm3, %ymm1, %ymm5       /* u2[i] * v2[j..] */
    vaddpd %ymm4, %ymm5, %ymm4       /* sum */
    
    /* A_row[j..j+3] is at rsi + rcx*8 */
    vmovapd (%rsi, %rcx, 8), %ymm6   /* A[i][j..j+3] */
    vaddpd %ymm6, %ymm4, %ymm6
    vmovapd %ymm6, (%rsi, %rcx, 8)
    
    add    $4, %rcx
    jmp    .p1_j_loop
    
.p1_j_tail:
    /* Scalar tail for j */
.p1_j_tail_loop:
    cmp    %r14, %rcx
    je     .p1_next_i
    
    movsd  (%r13, %rcx, 8), %xmm2
    movsd  (%r11, %rcx, 8), %xmm3
    mulsd  %xmm0, %xmm2        /* u1[i] * v1[j] */
    mulsd  %xmm1, %xmm3        /* u2[i] * v2[j] */
    addsd  %xmm2, %xmm3        /* sum */
    
    movsd  (%rsi, %rcx, 8), %xmm4
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%rsi, %rcx, 8)
    
    inc    %rcx
    jmp    .p1_j_tail_loop
    
.p1_next_i:
    inc    %rax
    jmp    .p1_i_loop
    
.p1_done:

    /* ---------------- Phase 2: Update x ---------------- */
    /* x[i] += beta * sum_j A[j][i] * y[j] */
    /* A is updated in Phase 1 */
    
    test   %r14, %r14
    je     .p2_done
    
    mov    $0, %rax             /* i = 0 */
    
.p2_i_loop:
    cmp    %r14, %rax
    je     .p2_done
    
    /* Init master acc */
    vxorpd %xmm1, %xmm1, %xmm1   /* master acc in xmm1 */
    
    /* j loop (scalar blocks of 4) */
    mov    $0, %rcx
    
.p2_j_loop:
    mov    %r14, %rdx
    sub    %rcx, %rdx
    cmp    $4, %rdx
    jb     .p2_j_tail
    
    /* 4 scalar ops as above, adding to xmm1 */
    /* j+0 */
    mov    %rcx, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm2
    movsd  (%r8, %rcx, 8), %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm1
    
    /* j+1 */
    mov    %rcx, %rdx
    add    $1, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm2
    movsd  8(%r8, %rcx, 8), %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm1
    
    /* j+2 */
    mov    %rcx, %rdx
    add    $2, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm2
    movsd  16(%r8, %rcx, 8), %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm1
    
    /* j+3 */
    mov    %rcx, %rdx
    add    $3, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm2
    movsd  24(%r8, %rcx, 8), %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm1
    
    add    $4, %rcx
    jmp    .p2_j_loop
    
.p2_j_tail:
.p2_j_tail_loop:
    cmp    %r14, %rcx
    je     .p2_finish_i
    
    mov    %rcx, %rdx
    mul    %r14
    add    %rax, %rdx
    movsd  (%rbx, %rdx, 8), %xmm2
    movsd  (%r8, %rcx, 8), %xmm3
    mulsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm1
    
    inc    %rcx
    jmp    .p2_j_tail_loop
    
.p2_finish_i:
    /* x[i] += beta * sum */
    movsd  -16(%rsp), %xmm2   /* beta */
    mulsd  %xmm2, %xmm1
    movsd  (%r9, %rax, 8), %xmm3
    addsd  %xmm1, %xmm3
    movsd  %xmm3, (%r9, %rax, 8)
    
    inc    %rax
    jmp    .p2_i_loop
    
.p2_done:

    /* ---------------- Phase 3: x += z ---------------- */
    /* x[i] += z[i] */
    /* Vectorized */
    test   %r14, %r14
    je     .p3_done
    
    mov    $0, %rax
    
.p3_loop:
    mov    %r14, %rdx
    sub    %rax, %rdx
    cmp    $4, %rdx
    jb     .p3_tail
    
    vmovapd (%r9, %rax, 8), %ymm0
    vmovapd (%rcx, %rax, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovapd %ymm0, (%r9, %rax, 8)
    
    add    $4, %rax
    jmp    .p3_loop
    
.p3_tail:
.p3_tail_loop:
    cmp    %r14, %rax
    je     .p3_done
    movsd  (%r9, %rax, 8), %xmm0
    movsd  (%rcx, %rax, 8), %xmm1
    addsd  %xmm1, %xmm0
    movsd  %xmm0, (%r9, %rax, 8)
    inc    %rax
    jmp    .p3_tail_loop
    
.p3_done:

    /* ---------------- Phase 4: Update w ---------------- */
    /* w[i] += alpha * sum_j A[i][j] * x[j] */
    /* A is row major. Row i is contiguous. */
    /* x is contiguous. */
    /* Dot product of A[i] and x. */
    
    test   %r14, %r14
    je     .p4_done
    
    mov    $0, %rax             /* i = 0 */
    
.p4_i_loop:
    cmp    %r14, %rax
    je     .p4_done
    
    /* Compute A row start */
    mov    %rax, %rdx
    mul    %r14
    shl    $3, %rdx
    lea    (%rbx, %rdx), %rsi   /* rsi = A[i] */
    
    /* Use scalar dot product for simplicity and to avoid complex tail handling in vector accumulator */
    vxorpd %xmm0, %xmm0, %xmm0   /* scalar acc */
    mov    $0, %rcx
    
.p4_j_loop:
    cmp    %r14, %rcx
    je     .p4_finish_i
    
    /* A[i][j] * x[j] */
    /* A[i][j] is at rsi + rcx*8 */
    movsd  (%rsi, %rcx, 8), %xmm1
    movsd  (%r9, %rcx, 8), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    
    inc    %rcx
    jmp    .p4_j_loop
    
.p4_finish_i:
    movsd  -8(%rsp), %xmm1   /* alpha */
    mulsd  %xmm1, %xmm0
    movsd  (%r10, %rax, 8), %xmm2  /* w[i] */
    addsd  %xmm0, %xmm2
    movsd  %xmm2, (%r10, %rax, 8)
    
    inc    %rax
    jmp    .p4_i_loop
    
.p4_done:

    /* Epilogue */
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    leave
    ret
