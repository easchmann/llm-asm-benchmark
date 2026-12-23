# heat3d.S — x86-64 AVX2 implementation
# void heat3d(long tsteps, long n, double *A, double *B)
# Performs tsteps iterations of the explicit 3D heat stencil.

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               # align stack

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r15              # tsteps
    movq    %rsi, %r12              # n
    movq    %rdx, %r13              # A
    movq    %rcx, %r14              # B

    # rbx = n-2 (interior count)
    movq    %r12, %rbx
    subq    $2, %rbx

    # Loop over tsteps
    testq   %r15, %r15
    jle     .Ldone

.Ltloop:
    # ---- Phase 1: B = A + 0.125 * Laplacian(A) ----
    movq    $1, %r10                # i = 1
.Li_loop1:
    cmpq    %rbx, %r10
    jg      .Li_done1

    movq    $1, %r11                # j = 1
.Lj_loop1:
    cmpq    %rbx, %r11
    jg      .Lj_done1

    # rdx = base offset = (i*n + j)*n
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    movq    %rax, %rdx

    movq    $1, %rcx                # k = 1
.Lk_loop1:
    cmpq    %rbx, %rcx
    jg      .Lk_done1

    # Check for full vector (4 doubles)
    movq    %rbx, %r8
    subq    %rcx, %r8
    cmpq    $4, %r8
    jge     .Lfull1
    jmp     .Lscalar1

.Lfull1:
    # Compute pointers
    movq    %rdx, %rax
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %rsi     # &A[i,j,k]
    leaq    (%r14,%rax,8), %rdi     # &B[i,j,k]

    # Load central and immediate neighbors (k-direction)
    vmovupd (%rsi), %ymm0
    vmovupd -8(%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2

    # j-1 plane
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    subq    $1, %r9
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %r8
    vmovupd (%r8), %ymm3

    # j+1 plane
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    addq    $1, %r9
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %r8
    vmovupd (%r8), %ymm4

    # i-1 plane
    movq    %r10, %rax
    subq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %r8
    vmovupd (%r8), %ymm5

    # i+1 plane
    movq    %r10, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %r8
    vmovupd (%r8), %ymm6

    # D_i = (i+1) - 2*central + (i-1)
    vaddpd  %ymm5, %ymm6, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5

    # D_j
    vaddpd  %ymm3, %ymm4, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3

    # D_k
    vaddpd  %ymm1, %ymm2, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1

    # Sum D's
    vaddpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm3

    # B = A + 0.125 * sum
    vmulpd  .Lconst_0125(%rip), %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0
    vmovupd %ymm0, (%rdi)

    addq    $4, %rcx
    addq    $32, %rdx               # base offset += 4 (4 doubles)
    jmp     .Lk_loop1

.Lscalar1:
    # Scalar fallback for remaining 1-3 elements
    movq    %rdx, %rax
    addq    %rcx, %rax
    leaq    (%r13,%rax,8), %rsi
    leaq    (%r14,%rax,8), %rdi

    movsd   (%rsi), %xmm0
    movsd   -8(%rsi), %xmm1
    movsd   8(%rsi), %xmm2

    # j-1
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    subq    $1, %r9
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm3

    # j+1
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    addq    $1, %r9
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm4

    # i-1
    movq    %r10, %rax
    subq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm5

    # i+1
    movq    %r10, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm6

    addsd   %xmm5, %xmm6
    subsd   %xmm0, %xmm6
    subsd   %xmm0, %xmm6

    addsd   %xmm3, %xmm4
    subsd   %xmm0, %xmm4
    subsd   %xmm0, %xmm4

    addsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2

    addsd   %xmm6, %xmm4
    addsd   %xmm2, %xmm4

    mulsd   .Lconst_0125_s(%rip), %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%rdi)

    incq    %rcx
    jmp     .Lk_loop1

.Lk_done1:
    incq    %r11
    jmp     .Lj_loop1
.Lj_done1:
    incq    %r10
    jmp     .Li_loop1
.Li_done1:

    # ---- Phase 2: A = B + 0.125 * Laplacian(B) ----
    movq    $1, %r10
.Li_loop2:
    cmpq    %rbx, %r10
    jg      .Li_done2

    movq    $1, %r11
.Lj_loop2:
    cmpq    %rbx, %r11
    jg      .Lj_done2

    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    movq    %rax, %rdx

    movq    $1, %rcx
.Lk_loop2:
    cmpq    %rbx, %rcx
    jg      .Lk_done2

    movq    %rbx, %r8
    subq    %rcx, %r8
    cmpq    $4, %r8
    jge     .Lfull2
    jmp     .Lscalar2

.Lfull2:
    movq    %rdx, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %rsi
    leaq    (%r13,%rax,8), %rdi

    vmovupd (%rsi), %ymm0
    vmovupd -8(%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2

    # j-1
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    subq    $1, %r9
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %r8
    vmovupd (%r8), %ymm3

    # j+1
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    addq    $1, %r9
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %r8
    vmovupd (%r8), %ymm4

    # i-1
    movq    %r10, %rax
    subq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %r8
    vmovupd (%r8), %ymm5

    # i+1
    movq    %r10, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %r8
    vmovupd (%r8), %ymm6

    vaddpd  %ymm5, %ymm6, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5
    vsubpd  %ymm0, %ymm5, %ymm5

    vaddpd  %ymm3, %ymm4, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3

    vaddpd  %ymm1, %ymm2, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1

    vaddpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm3

    vmulpd  .Lconst_0125(%rip), %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0
    vmovupd %ymm0, (%rdi)

    addq    $4, %rcx
    addq    $32, %rdx
    jmp     .Lk_loop2

.Lscalar2:
    movq    %rdx, %rax
    addq    %rcx, %rax
    leaq    (%r14,%rax,8), %rsi
    leaq    (%r13,%rax,8), %rdi

    movsd   (%rsi), %xmm0
    movsd   -8(%rsi), %xmm1
    movsd   8(%rsi), %xmm2

    # j-1
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    subq    $1, %r9
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r14,%rax,8), %xmm3

    # j+1
    movq    %r10, %rax
    imulq   %r12, %rax
    movq    %r11, %r9
    addq    $1, %r9
    addq    %r9, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r14,%rax,8), %xmm4

    # i-1
    movq    %r10, %rax
    subq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r14,%rax,8), %xmm5

    # i+1
    movq    %r10, %rax
    addq    $1, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r14,%rax,8), %xmm6

    addsd   %xmm5, %xmm6
    subsd   %xmm0, %xmm6
    subsd   %xmm0, %xmm6

    addsd   %xmm3, %xmm4
    subsd   %xmm0, %xmm4
    subsd   %xmm0, %xmm4

    addsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2

    addsd   %xmm6, %xmm4
    addsd   %xmm2, %xmm4

    mulsd   .Lconst_0125_s(%rip), %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%rdi)

    incq    %rcx
    jmp     .Lk_loop2

.Lk_done2:
    incq    %r11
    jmp     .Lj_loop2
.Lj_done2:
    incq    %r10
    jmp     .Li_loop2
.Li_done2:

    decq    %r15
    jnz     .Ltloop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 32
.Lconst_0125:
    .double 0.125, 0.125, 0.125, 0.125
.Lconst_0125_s:
    .double 0.125

.Lend:
    .size heat3d, .Lend - heat3d
