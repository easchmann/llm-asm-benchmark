/* gemver.x86-64 Linux, System V calling convention */
/* Uses AVX/AVX2 instructions (YMM registers) */

.text
.globl gemver
.p2align 4
gemver:
    push   %rbp
    mov    %rsp, %rbp
    sub    $0x30, %rsp       /* Allocate 48 bytes for local variables */

    /* Save callee-saved registers */
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    /* Map arguments to registers */
    /* System V x86-64 ABI:
       1st arg: rdi (n)
       2nd arg: xmm0 (alpha)
       3rd arg: xmm1 (beta)
       4th arg: rdx (A)
       5th arg: rcx (u1)
       6th arg: r8  (v1)
       7th arg: r9  (u2)
       8th arg: [rsp+16] (v2)
       9th arg: [rsp+24] (w)
       10th arg: [rsp+32] (x)
       11th arg: [rsp+40] (y)
       12th arg: [rsp+48] (z)
    */

    mov    %rdi, %r14           /* r14 = n */
    movsd  %xmm0, -8(%rsp)     /* Store alpha */
    movsd  %xmm1, -16(%rsp)    /* Store beta */

    mov    %rdx, %rbx           /* rbx = A */
    mov    %rcx, %r12           /* r12 = u1 */
    mov    %r8,  %r13           /* r13 = v1 */
    mov    %r9,  %r15           /* r15 = u2 */

    /* Load stack args */
    /* Original RSP was at entry + 0 (before push rbp).
       After push rbp, RSP = entry - 8.
       Stack args start at original RSP + 16 (because 6 register args).
       So v2 is at (rbp + 16) because rbp = entry - 8, so entry = rbp + 8.
       v2 is at entry + 16 = rbp + 24?
       Let's trace carefully.
       Entry: RSP points to return address.
       Push RBP: [RSP] = RBP. RSP -= 8.
       RBP now points to saved RBP.
       Return address is at 8(RBP).
       The arguments passed on stack are *after* the return address.
       The first 6 arguments are in registers.
       The 7th argument (u2) was in r9.
       The 8th argument (v2) is the first one on the stack.
       So v2 is at 16(RBP).
       w is at 24(RBP).
       x is at 32(RBP).
       y is at 40(RBP).
       z is at 48(RBP).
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
    vmovupd (%r13, %rcx, 8), %ymm2   /* v1[j..j+3] */
    vmovupd (%r11, %rcx, 8), %ymm3   /* v2[j..j+3] */

    vmulpd %ymm2, %ymm0, %ymm4       /* u1[i] * v1[j..] */
    vmulpd %ymm3, %ymm1, %ymm5       /* u2[i] * v2[j..] */
    vaddpd %ymm4, %ymm5, %ymm4       /* sum */

    /* A_row[j..j+3] is at rsi + rcx*8 */
    vmovupd (%rsi, %rcx, 8), %ymm6   /* A[i][j..j+3] */
    vaddpd %ymm6, %ymm4, %ymm6
    vmovupd %ymm6, (%rsi, %rcx, 8)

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

    vmovupd (%r9, %rax, 8), %ymm0
    vmovupd (%rcx, %rax, 8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9, %rax, 8)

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
