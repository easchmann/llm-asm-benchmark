.globl atax
.type  atax, @function

atax:
    // Standard prologue
    pushq %rbp
    movq  %rsp, %rbp
    movq  %rsp, %r15
    // Align stack to 16 bytes (rsp is 16-byte aligned at entry after call, then -8 after push rbp)
    andq  $-16, %rsp
    subq  $32, %rsp       // 32 bytes for spilling scalar temporaries

    // Arguments:
    // rdi = m
    // rsi = n
    // rdx = A
    // rcx = x
    // r8  = y
    // r9  = tmp

    // Keep m and n on the stack (rdi/rsi will be clobbered)
    movq  %rdi, 0(%rsp)   // m
    movq  %rsi, 8(%rsp)   // n

    // -------------------------------------------------------------------
    // tmp[i] = sum_j A[i,j] * x[j]
    // -------------------------------------------------------------------
    vxorpd %ymm7, %ymm7, %ymm7   // accumulator ymm7 (low 4), used pairwise

    movq %r9, %r10        // tmp pointer (running)
    movq %rdx, %rax       // A row pointer (running)
    movq %rdi, %r11       // m counter

tmp_outer:
    testq %r11, %r11
    jz tmp_done

    // accumulator for the row
    vxorpd %ymm6, %ymm6, %ymm6   // 4 accumulators (pairs)
    vpxord %xmm5, %xmm5, %xmm5   // scalar accumulator

    movq %rcx, %r12       // x pointer (running)
    movq %rsi, %r13       // n counter current

    cmpq $16, %r13
    jb tmp_small

// Vector pipeline for n >= 16
// r13 = n, process 8 doubles/iteration for main, then 4, then scalar
tmp_vec8:
    vmovupd (%rax), %ymm0
    vmovupd (%r12), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    vmovupd 32(%rax), %ymm0
    vmovupd 32(%r12), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm7, %ymm7
    addq $64, %rax
    addq $64, %r12
    subq $8, %r13
    cmpq $8, %r13
    jae tmp_vec8

    jmp tmp_small

tmp_small:
    cmpq $4, %r13
    jb tmp_tail

    vmovupd (%rax), %ymm0
    vmovupd (%r12), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    addq $32, %rax
    addq $32, %r12
    subq $4, %r13

tmp_tail:
    testq %r13, %r13
    jz tmp_reduce

    movsd (%rax), %xmm0
    mulsd (%r12), %xmm0
    addsd %xmm0, %xmm5
    addq $8, %rax
    addq $8, %r12
    decq %r13
    jmp tmp_tail

tmp_reduce:
    vextractf128 $1, %ymm6, %xmm2   // xmm2 = high half
    vextractf128 $1, %ymm7, %xmm3
    vaddpd %xmm2, %xmm6, %xmm6      // xmm6 = sum ymm6
    vaddpd %xmm3, %xmm7, %xmm7      // xmm7 = sum ymm7
    vaddpd %xmm6, %xmm7, %xmm4      // total = xmm6 + xmm7
    vaddsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, 8(%xmm4), %xmm4   // horizontal add (low + next)

    vmovsd %xmm4, (%r10)
    addq $8, %r10

    decq %r11
    jmp tmp_outer

tmp_done:

    // -------------------------------------------------------------------
    // y = A^T * tmp
    // First: zero y completely
    // -------------------------------------------------------------------
    movq %r8, %rax        // y ptr running
    movq 8(%rsp), %rdi    // n
    vpxor %xmm0, %xmm0, %xmm0
    testq %rdi, %rdi
    jz ab_to_y

y_zero_loop:
    vmovups %xmm0, (%rax)  // clear 2 doubles
    addq $16, %rax
    subq $2, %rdi
    jg y_zero_loop

ab_to_y:
    // Outer loop over rows i, adding A[i,j]*tmp[i] to y[j]
    movq %rdx, %rax        // A row pointer
    movq %r9, %r11         // tmp pointer
    movq 0(%rsp), %r12     // m counter

y_outer:
    testq %r12, %r12
    jz y_done

    vbroadcastsd (%r11), %ymm15   // broadcast tmp[i] into ymm15

    movq 8(%rsp), %r13    // n counter
    movq %r8, %r14        // y ptr running
    // rax = &A[i,0]

    cmpq $8, %r13
    jb y_small

y_vec:
    vmovupd (%rax), %ymm0
    vmulpd %ymm15, %ymm0, %ymm1
    vaddpd (%r14), %ymm1, %ymm1
    vmovupd %ymm1, (%r14)
    addq $32, %rax
    addq $32, %r14
    subq $4, %r13
    cmpq $4, %r13
    jae y_vec

y_small:
    cmpq $2, %r13
    jb y_tail

    vmovupd (%rax), %xmm0      // 2 doubles
    vmulpd %xmm15, %xmm0, %xmm1
    vaddpd (%r14), %xmm1, %xmm1
    vmovupd %xmm1, (%r14)
    addq $16, %rax
    addq $16, %r14
    subq $2, %r13

y_tail:
    testq %r13, %r13
    jz y_next_row

    vmovsd (%rax), %xmm0
    vmulsd %xmm15, %xmm0, %xmm1
    vaddsd (%r14), %xmm1, %xmm1
    vmovsd %xmm1, (%r14)
    addq $8, %rax
    addq $8, %r14
    decq %r13
    jmp y_tail

y_next_row:
    addq $8, %r11
    decq %r12
    jmp y_outer

y_done:
    movq %r15, %rsp
    popq %rbp
    ret

.size atax, .-atax
