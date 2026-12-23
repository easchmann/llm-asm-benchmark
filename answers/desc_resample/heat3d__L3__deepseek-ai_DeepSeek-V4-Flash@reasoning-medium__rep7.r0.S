    .text
    .globl heat3d

// Macro to perform one sweep from src_ptr to dst_ptr
// Requires: n in %r13, n^2 in %rbx, constants 0.125/0.25 in ymm7/ymm8
// Uses: r8, r9, r10, r11, rcx, rdx, rsi, rdi, rbp, r12 (pushed inside)
.macro HEAT_SWEEP src_ptr, dst_ptr
    pushq %r12
    movq \src_ptr, %rsi
    movq \dst_ptr, %rdi

    // i loop (1 .. n-2)
    movq $1, %r8
.Li_start_\@:
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %r8
    jg .Li_end_\@

    // offset_i = i * n^2  (stored in rbp, preserved across j loop)
    movq %r8, %rbp
    imulq %rbx, %rbp

    // j loop (1 .. n-2)
    movq $1, %r9
.Lj_start_\@:
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %r9
    jg .Lj_end_\@

    // offset_ij = offset_i + j*n
    movq %r9, %rcx
    imulq %r13, %rcx
    addq %rbp, %rcx

    // r10 = &src[i,j,0], r11 = &dst[i,j,0]
    lea (%rsi,%rcx,8), %r10
    lea (%rdi,%rcx,8), %r11

    // k loop, start at 1
    movq $1, %rdx

    // vector loop: while k <= n-5
    movq %r13, %rax
    subq $5, %rax
    cmpq %rax, %rdx
    jg .Lvec_done_\@

.Lvec_loop_\@:
    // load center 4 doubles
    vmovupd (%r10,%rdx,8), %ymm0

    // left neighbor (i-1,j,k)
    movq %rbx, %rcx
    imulq $8, %rcx, %rcx          // n^2 * 8
    lea (%r10,%rdx,8), %r12
    subq %rcx, %r12
    vmovupd (%r12), %ymm1

    // right neighbor (i+1,j,k)
    lea (%r10,%rdx,8), %r12
    addq %rcx, %r12
    vmovupd (%r12), %ymm2

    // down/up neighbors (j-1 and j+1)
    movq %r13, %rcx
    imulq $8, %rcx, %rcx          // n * 8
    lea (%r10,%rdx,8), %r12
    subq %rcx, %r12
    vmovupd (%r12), %ymm3
    lea (%r10,%rdx,8), %r12
    addq %rcx, %r12
    vmovupd (%r12), %ymm4

    // back/front neighbors (k-1 and k+1)
    lea (%r10,%rdx,8), %r12
    subq $8, %r12
    vmovupd (%r12), %ymm5
    lea (%r10,%rdx,8), %r12
    addq $8, %r12
    vmovupd (%r12), %ymm6

    // sum neighbors
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm6, %ymm1, %ymm1
    vmulpd %ymm7, %ymm1, %ymm1   // *0.125
    vmulpd %ymm8, %ymm0, %ymm0   // *0.25
    vaddpd %ymm0, %ymm1, %ymm0

    // store destination
    vmovupd %ymm0, (%r11,%rdx,8)

    addq $4, %rdx
    movq %r13, %rax
    subq $5, %rax
    cmpq %rax, %rdx
    jle .Lvec_loop_\@
.Lvec_done_\@:

    // scalar tail: while k <= n-2
    movq %r13, %rax
    subq $2, %rax    // n-2
.Lscalar_loop_\@:
    cmpq %rax, %rdx
    jg .Lscalar_done_\@

    // scalar center
    vmovsd (%r10,%rdx,8), %xmm0

    // left
    movq %rbx, %rcx
    imulq $8, %rcx, %rcx
    lea (%r10,%rdx,8), %r12
    subq %rcx, %r12
    vmovsd (%r12), %xmm1

    // right
    lea (%r10,%rdx,8), %r12
    addq %rcx, %r12
    vmovsd (%r12), %xmm2

    // down
    movq %r13, %rcx
    imulq $8, %rcx, %rcx
    lea (%r10,%rdx,8), %r12
    subq %rcx, %r12
    vmovsd (%r12), %xmm3

    // up
    lea (%r10,%rdx,8), %r12
    addq %rcx, %r12
    vmovsd (%r12), %xmm4

    // back
    lea (%r10,%rdx,8), %r12
    subq $8, %r12
    vmovsd (%r12), %xmm5

    // front
    lea (%r10,%rdx,8), %r12
    addq $8, %r12
    vmovsd (%r12), %xmm6

    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vaddsd %xmm6, %xmm1, %xmm1
    vmulsd %xmm7, %xmm1, %xmm1
    vmulsd %xmm8, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%r11,%rdx,8)

    incq %rdx
    jmp .Lscalar_loop_\@
.Lscalar_done_\@:

    // end of k loop -> next j
    incq %r9
    jmp .Lj_start_\@
.Lj_end_\@:

    // end of j loop -> next i
    incq %r8
    jmp .Li_start_\@
.Li_end_\@:

    popq %r12
.endm

// void heat3d(long tsteps, long n, double *A, double *B)
// rdi = tsteps, rsi = n, rdx = A, rcx = B
heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Save arguments
    movq %rdi, %r12    // tsteps
    movq %rsi, %r13    // n
    movq %rdx, %r14    // A
    movq %rcx, %r15    // B

    // n^2
    movq %r13, %rbx
    imulq %r13, %rbx

    // Load constants 0.125 and 0.25 into ymm7, ymm8
    movq $0x3FC0000000000000, %rax   // 0.125
    vmovq %rax, %xmm7
    vbroadcastsd %xmm7, %ymm7
    movq $0x3FD0000000000000, %rax   // 0.25
    vmovq %rax, %xmm8
    vbroadcastsd %xmm8, %ymm8

    // Tsteps loop
.Ltsteps:
    testq %r12, %r12
    jz .Lend

    // Sweep 1: A -> B
    HEAT_SWEEP %r14, %r15
    // Sweep 2: B -> A
    HEAT_SWEEP %r15, %r14

    decq %r12
    jmp .Ltsteps
.Lend:

    // Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
