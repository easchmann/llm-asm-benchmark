// void mm3(long ni, long nj, long nk, long nl, long nm,
//          double *E, const double *A, const double *B,
//          double *F, const double *C, const double *D,
//          double *G)
//
// E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
// F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
// G = E * F   (ni x nl) = (ni x nj) * (nj x nl)

.text
.globl mm3
.type mm3,@function
mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    // rsp is now entry_rsp - 48; stack args are at entry_rsp+8.. => rsp+56..
    movq 56(%rsp), %rax   // A
    movq 64(%rsp), %r15   // B
    movq 72(%rsp), %r14   // F
    movq 80(%rsp), %r13   // C
    movq 88(%rsp), %r12   // D
    movq 96(%rsp), %rbx   // G

    sub $96, %rsp
    // local frame layout:
    // 0: ni, 8: nj, 16: nk, 24: nl, 32: nm
    // 40: E, 48: A, 56: B, 64: F, 72: C, 80: D, 88: G
    movq %rdi, 0(%rsp)
    movq %rsi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rcx, 24(%rsp)
    movq %r8, 32(%rsp)
    movq %r9, 40(%rsp)
    movq %rax, 48(%rsp)
    movq %r15, 56(%rsp)
    movq %r14, 64(%rsp)
    movq %r13, 72(%rsp)
    movq %r12, 80(%rsp)
    movq %rbx, 88(%rsp)

    // Step 1: E(ni x nj) = A(ni x nk) * B(nk x nj)
    movq 0(%rsp), %r10
    movq 8(%rsp), %r11
    movq 16(%rsp), %rbx
    movq 48(%rsp), %rsi
    movq 56(%rsp), %rdx
    movq 40(%rsp), %rdi
    call mm3_matmul

    // Step 2: F(nj x nl) = C(nj x nm) * D(nm x nl)
    movq 8(%rsp), %r10
    movq 24(%rsp), %r11
    movq 32(%rsp), %rbx
    movq 72(%rsp), %rsi
    movq 80(%rsp), %rdx
    movq 64(%rsp), %rdi
    call mm3_matmul

    // Step 3: G(ni x nl) = E(ni x nj) * F(nj x nl)
    movq 0(%rsp), %r10
    movq 24(%rsp), %r11
    movq 8(%rsp), %rbx
    movq 40(%rsp), %rsi
    movq 64(%rsp), %rdx
    movq 88(%rsp), %rdi
    call mm3_matmul

    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size mm3, .-mm3

// ---------------------------------------------------------------
// mm3_matmul: Dest(R x C) = Left(R x K) * Right(K x C), row-major.
// Inputs: r10=R, r11=C, rbx=K, rsi=Left, rdx=Right, rdi=Dest
// All general regs may be clobbered (callee-saved ones restored).
// ---------------------------------------------------------------
.type mm3_matmul,@function
mm3_matmul:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    sub $48, %rsp
    // 0:R 8:C 16:K 24:Left 32:Right 40:Dest
    movq %r10, 0(%rsp)
    movq %r11, 8(%rsp)
    movq %rbx, 16(%rsp)
    movq %rsi, 24(%rsp)
    movq %rdx, 32(%rsp)
    movq %rdi, 40(%rsp)

    xor %r8, %r8               // i = 0
.mm_row_loop:
    cmp 0(%rsp), %r8
    jge .mm_row_done

    xor %r9, %r9                // j = 0
.mm_col_loop:
    movq 8(%rsp), %r11          // C
    movq %r11, %rax
    sub %r9, %rax               // remaining = C - j
    cmp $4, %rax
    jl .mm_col_scalar

    vxorpd %ymm0, %ymm0, %ymm0

    xor %r12, %r12              // k = 0
    movq 16(%rsp), %r13         // K
    movq 24(%rsp), %r14         // Left
    movq 32(%rsp), %r15         // Right

    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %r14    // &Left[i*K]

.mm_kloop4:
    cmp %r13, %r12
    jge .mm_kloop4_done

    vbroadcastsd (%r14,%r12,8), %ymm1   // Left[i,k] broadcast

    movq %r12, %rax
    imulq %r11, %rax
    addq %r9, %rax
    leaq (%r15,%rax,8), %rax
    vmovupd (%rax), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0

    inc %r12
    jmp .mm_kloop4

.mm_kloop4_done:
    movq 40(%rsp), %rax
    movq %r8, %rcx
    imulq %r11, %rcx
    addq %r9, %rcx
    leaq (%rax,%rcx,8), %rax
    vmovupd %ymm0, (%rax)

    add $4, %r9
    jmp .mm_col_loop

.mm_col_scalar:
    cmp %r11, %r9
    jge .mm_row_next

    xorpd %xmm0, %xmm0
    xor %r12, %r12
    movq 16(%rsp), %r13
    movq 24(%rsp), %r14
    movq 32(%rsp), %r15

    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %r14

.mm_kloops:
    cmp %r13, %r12
    jge .mm_kloops_done
    movsd (%r14,%r12,8), %xmm1
    movq %r12, %rax
    imulq %r11, %rax
    addq %r9, %rax
    movsd (%r15,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r12
    jmp .mm_kloops

.mm_kloops_done:
    movq 40(%rsp), %rax
    movq %r8, %rcx
    imulq %r11, %rcx
    addq %r9, %rcx
    leaq (%rax,%rcx,8), %rax
    movsd %xmm0, (%rax)

    inc %r9
    jmp .mm_col_scalar

.mm_row_next:
    inc %r8
    jmp .mm_row_loop

.mm_row_done:
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size mm3_matmul, .-mm3_matmul
