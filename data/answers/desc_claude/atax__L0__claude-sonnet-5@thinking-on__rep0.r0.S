    .text
    .globl atax
    .type atax, @function
atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    movq %rdi, %rbx        # rbx = m
    movq %rsi, %r14        # r14 = n
    movq %rdx, %r12        # r12 = row pointer (A + i*n), starts at A
    movq %rcx, %r13        # r13 = x pointer
    movq %r8,  %r15        # r15 = y pointer
    movq %r9,  %rbp        # rbp = tmp pointer

    movq %r14, %r10
    andq $-4, %r10         # r10 = n rounded down to multiple of 4

    # ---- zero y[0 .. n-1] ----
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rax, %rax
.Lzero_vec:
    cmpq %r10, %rax
    jge .Lzero_rem
    vmovupd %ymm0, (%r15,%rax,8)
    addq $4, %rax
    jmp .Lzero_vec
.Lzero_rem:
    cmpq %r14, %rax
    jge .Lzero_done
    vmovsd %xmm0, (%r15,%rax,8)
    incq %rax
    jmp .Lzero_rem
.Lzero_done:

    xorq %r9, %r9           # i = 0
.Louter:
    cmpq %rbx, %r9
    jge .Lout_done

    # ---- dot product: tmp[i] = sum_j A[row+j]*x[j] ----
    vxorpd %ymm1, %ymm1, %ymm1
    xorq %rax, %rax
.Ldot_vec:
    cmpq %r10, %rax
    jge .Ldot_rem_setup
    vmovupd (%r12,%rax,8), %ymm2
    vmovupd (%r13,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    addq $4, %rax
    jmp .Ldot_vec
.Ldot_rem_setup:
    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
.Ldot_rem_loop:
    cmpq %r14, %rax
    jge .Ldot_done
    vmovsd (%r12,%rax,8), %xmm6
    vmulsd (%r13,%rax,8), %xmm6, %xmm6
    vaddsd %xmm6, %xmm1, %xmm1
    incq %rax
    jmp .Ldot_rem_loop
.Ldot_done:
    vmovsd %xmm1, (%rbp,%r9,8)   # tmp[i] = sum

    vbroadcastsd %xmm1, %ymm7    # broadcast tmp[i]

    # ---- y[j] += A[row+j]*tmp[i] ----
    xorq %rax, %rax
.Lacc_vec:
    cmpq %r10, %rax
    jge .Lacc_rem_setup
    vmovupd (%r12,%rax,8), %ymm2
    vmulpd %ymm2, %ymm7, %ymm3
    vmovupd (%r15,%rax,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rax,8)
    addq $4, %rax
    jmp .Lacc_vec
.Lacc_rem_setup:
    vmovsd (%rbp,%r9,8), %xmm1   # reload scalar tmp[i]
.Lacc_rem_loop:
    cmpq %r14, %rax
    jge .Lacc_done
    vmovsd (%r12,%rax,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%r15,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r15,%rax,8)
    incq %rax
    jmp .Lacc_rem_loop
.Lacc_done:

    leaq (%r12,%r14,8), %r12    # advance row pointer by n doubles
    incq %r9
    jmp .Louter

.Lout_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size atax, .-atax
