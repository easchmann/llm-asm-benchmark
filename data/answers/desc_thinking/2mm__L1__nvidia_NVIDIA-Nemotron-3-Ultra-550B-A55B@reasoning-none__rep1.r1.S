#include <immintrin.h>

.section .rodata
.align 32
pdp2_const:
    .quad 0x0000000100000000
    .quad 0x0000000300000002
    .quad 0x0000000500000004
    .quad 0x0000000700000006

.section .text
.globl mm2
.type mm2, @function

mm2:
    # ============ Prologue / register save ============
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A
    # [rsp+8]=B, [rsp+16]=C, [rsp+24]=D (after pushes)

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r12      # ni
    movq %rsi, %r13      # nj
    movq %rdx, %r14      # nk
    movq %rcx, %r15      # nl

    # Load stack arguments (6 pushes = 48 bytes offset)
    movq 48(%rsp), %rdi  # B
    movq 56(%rsp), %rsi  # C
    movq 64(%rsp), %rdx  # D

    # r8=tmp, r9=A already in registers
    # Register map now:
    # r12=ni, r13=nj, r14=nk, r15=nl
    # r8=tmp, r9=A, rdi=B, rsi=C, rdx=D
    # rax, rbx, rcx, r10, r11 free for indices

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1   # ymm1 = beta

    # ============ Phase 1: tmp = alpha * A * B ============
    # A: ni x nk (r9), B: nk x nj (rdi), tmp: ni x nj (r8)
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # Loop i outer, j inner (vectorized by 4)

    xorq %rax, %rax              # i = 0
.L_i_loop:
    # A row base: A + i * nk
    imulq %r14, %rax             # rax = i * nk
    leaq (%r9,%rax,8), %r10      # r10 = &A[i][0]

    xorq %rbx, %rbx              # j = 0
.L_j_loop:
    cmpq %r13, %rbx
    jae .L_i_next                # if j >= nj, next i

    # Check if we can process 4 columns (j+4 <= nj)
    leaq 4(%rbx), %rcx
    cmpq %r13, %rcx
    jbe .L_j_vec                 # vectorized path

    # -------- Scalar j (remainder) --------
    vxorpd %xmm3, %xmm3, %xmm3   # accumulator
    xorq %rcx, %rcx              # k = 0
.L_k_scalar:
    vmovsd (%r10,%rcx,8), %xmm4      # A[i][k]
    imulq %r13, %rcx                 # rcx = k * nj
    vmovsd (%rdi,%rcx,8,%rbx,8), %xmm5  # B[k][j] = B + k*nj + j
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    incq %rcx
    cmpq %r14, %rcx
    jne .L_k_scalar

    vmulsd %xmm0, %xmm3, %xmm3       # * alpha
    # Store to tmp[i][j]
    imulq %r13, %rax                 # rax = i * nj (tmp stride)
    vmovsd %xmm3, (%r8,%rax,8,%rbx,8)
    incq %rbx
    jmp .L_j_loop

    # -------- Vectorized j (4 columns) --------
.L_j_vec:
    vxorpd %ymm3, %ymm3, %ymm3   # acc0
    vxorpd %ymm4, %ymm4, %ymm4   # acc1
    vxorpd %ymm5, %ymm5, %ymm5   # acc2
    vxorpd %ymm6, %ymm6, %ymm6   # acc3

    xorq %rcx, %rcx              # k = 0
.L_k_vec:
    # Load A[i][k] and broadcast to 4 YMM registers
    vmovsd (%r10,%rcx,8), %xmm7
    vbroadcastsd %xmm7, %ymm7
    vbroadcastsd %xmm7, %ymm8
    vbroadcastsd %xmm7, %ymm9
    vbroadcastsd %xmm7, %ymm10

    # Load B[k][j..j+3] (contiguous in memory)
    imulq %r13, %rcx                 # rcx = k * nj
    vmovapd (%rdi,%rcx,8,%rbx,8), %ymm11  # B + k*nj + j

    # Multiply and accumulate
    vmulpd %ymm11, %ymm7, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3

    incq %rcx
    cmpq %r14, %rcx
    jne .L_k_vec

    # Multiply by alpha
    vmulpd %ymm0, %ymm3, %ymm3

    # Store to tmp[i][j..j+3]
    imulq %r13, %rax                 # rax = i * nj
    vmovapd %ymm3, (%r8,%rax,8,%rbx,8)

    addq $4, %rbx
    jmp .L_j_loop

.L_i_next:
    incq %rax
    cmpq %r12, %rax
    jne .L_i_loop

    # ============ Phase 2: D = beta * D + tmp * C ============
    # tmp: ni x nj (r8), C: nj x nl (rsi), D: ni x nl (rdx)
    # D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
    # Loop i outer, l inner (vectorized by 4)

    xorq %rax, %rax              # i = 0
.L_i_loop2:
    # tmp row base: tmp + i * nj
    imulq %r13, %rax
    leaq (%r8,%rax,8), %r10      # r10 = &tmp[i][0]

    # D row base: D + i * nl
    imulq %r15, %rax
    leaq (%rdx,%rax,8), %r11     # r11 = &D[i][0]

    xorq %rbx, %rbx              # l = 0
.L_l_loop:
    cmpq %r15, %rbx
    jae .L_i_next2               # if l >= nl, next i

    leaq 4(%rbx), %rcx
    cmpq %r15, %rcx
    jbe .L_l_vec                 # vectorized path

    # -------- Scalar l (remainder) --------
    vmovsd (%r11,%rbx,8), %xmm3      # D[i][l]
    vmulsd %xmm1, %xmm3, %xmm3       # beta * D[i][l]

    xorq %rcx, %rcx              # j = 0
.L_j_loop2_s:
    vmovsd (%r10,%rcx,8), %xmm4      # tmp[i][j]
    imulq %r15, %rcx                 # rcx = j * nl
    vmovsd (%rsi,%rcx,8,%rbx,8), %xmm5  # C[j][l]
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    incq %rcx
    cmpq %r13, %rcx
    jne .L_j_loop2_s

    vmovsd %xmm3, (%r11,%rbx,8)      # Store D[i][l]
    incq %rbx
    jmp .L_l_loop

    # -------- Vectorized l (4 columns) --------
.L_l_vec:
    # Load beta * D[i][l..l+3]
    vmovapd (%r11,%rbx,8), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3       # ymm3 = beta * D[i][l..l+3]

    xorq %rcx, %rcx              # j = 0
.L_j_loop2_vec:
    # Load tmp[i][j] and broadcast
    vmovsd (%r10,%rcx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vbroadcastsd %xmm4, %ymm5
    vbroadcastsd %xmm4, %ymm6
    vbroadcastsd %xmm4, %ymm7

    # Load C[j][l..l+3]
    imulq %r15, %rcx                 # rcx = j * nl
    vmovapd (%rsi,%rcx,8,%rbx,8), %ymm8  # C + j*nl + l

    # Multiply and accumulate
    vmulpd %ymm8, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    incq %rcx
    cmpq %r13, %rcx
    jne .L_j_loop2_vec

    # Store to D
    vmovapd %ymm3, (%r11,%rbx,8)

    addq $4, %rbx
    jmp .L_l_loop

.L_i_next2:
    incq %rax
    cmpq %r12, %rax
    jne .L_i_loop2

    # ============ Epilogue ============
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
