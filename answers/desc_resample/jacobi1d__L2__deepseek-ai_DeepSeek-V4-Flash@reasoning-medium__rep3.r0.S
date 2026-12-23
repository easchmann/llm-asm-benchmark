    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq %rdi, %r8          # save tsteps
    movq %rsi, %r9          # save n
    movq %rdx, %r10         # A pointer
    movq %rcx, %r11         # B pointer

    # Load constant 3.0 into ymm4 once
    vmovupd .LC0(%rip), %ymm4

    testq %r8, %r8
    jz  .end_func

.loop_tsteps:
    # ========== First pass: B[i] = (A[i-1]+A[i]+A[i+1]) / 3 ==========
    movq $1, %rax               # i = 1
    leaq -5(%r9), %rdx         # max vector index = n-5
    cmpq %rdx, %rax
    jg  .B_scalar

.B_vec_loop:
    cmpq %rdx, %rax
    jg  .B_scalar
    # Load A[i-1], A[i], A[i+1] (4 doubles each, unaligned)
    vmovupd -8(%r10,%rax,8), %ymm0
    vmovupd (%r10,%rax,8), %ymm1
    vmovupd 8(%r10,%rax,8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)   # store B[i..i+3]
    addq $4, %rax
    jmp .B_vec_loop

.B_scalar:
    leaq -2(%r9), %rcx         # max scalar index = n-2
    cmpq %rcx, %rax
    jg  .B_done
.B_scalar_loop:
    movsd -8(%r10,%rax,8), %xmm0
    movsd (%r10,%rax,8), %xmm1
    movsd 8(%r10,%rax,8), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd .LC0_s(%rip), %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r11,%rax,8)
    incq %rax
    cmpq %rcx, %rax
    jle .B_scalar_loop
.B_done:

    # ========== Second pass: A[i] = (B[i-1]+B[i]+B[i+1]) / 3 ==========
    movq $1, %rax
    leaq -5(%r9), %rdx
    cmpq %rdx, %rax
    jg  .A_scalar

.A_vec_loop:
    cmpq %rdx, %rax
    jg  .A_scalar
    vmovupd -8(%r11,%rax,8), %ymm0
    vmovupd (%r11,%rax,8), %ymm1
    vmovupd 8(%r11,%rax,8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax,8)
    addq $4, %rax
    jmp .A_vec_loop

.A_scalar:
    leaq -2(%r9), %rcx
    cmpq %rcx, %rax
    jg  .A_done
.A_scalar_loop:
    movsd -8(%r11,%rax,8), %xmm0
    movsd (%r11,%rax,8), %xmm1
    movsd 8(%r11,%rax,8), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd .LC0_s(%rip), %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    incq %rax
    cmpq %rcx, %rax
    jle .A_scalar_loop
.A_done:

    decq %r8
    jnz .loop_tsteps

.end_func:
    ret

    .section .rodata
    .align 32
.LC0:
    .double 3.0, 3.0, 3.0, 3.0
.LC0_s:
    .double 3.0
    .size jacobi1d, .-jacobi1d
