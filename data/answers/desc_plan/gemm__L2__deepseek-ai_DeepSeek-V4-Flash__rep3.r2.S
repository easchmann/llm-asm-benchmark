    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved / stable registers
    movq %rsi, %rbx          # rbx = nj
    movq %rdx, %r14          # r14 = nk
    movq %rdi, %r13          # r13 = ni (used as outer counter)

    # Keep alpha and beta in xmm12, xmm13 (use movsd, not vmovsd for scalar)
    movsd %xmm0, %xmm12
    movsd %xmm1, %xmm13

    # r15 = pointer to C (we'll advance it per row)
    movq %rcx, %r15

    # r12 = pointer to A (advance per row)
    movq %r8, %r12

    # Outer loop over i (rows of C / A)
    xorq %r11, %r11          # i = 0
.Li_loop:
    cmpq %r13, %r11
    jge .Ldone

    # ---- Initialize C row with beta * C[i, :] ----
    movq %r15, %rcx          # rcx = row base of C
    movq %rbx, %rax          # rax = nj (column count)
    xorq %rdx, %rdx          # j = 0

    # vector init (4 doubles per iteration)
    movq %rax, %rsi
    shrq $2, %rsi            # number of 4-wide vector iterations
    testq %rsi, %rsi
    jz .Linit_tail

.Linit_vec:
    vmovupd (%rcx), %ymm0
    vmulpd %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq $32, %rcx           # 4 doubles = 32 bytes
    decq %rsi
    jnz .Linit_vec

.Linit_tail:
    movq %rbx, %rsi
    andq $3, %rsi            # remaining columns (0..3)
    testq %rsi, %rsi
    jz .Linit_done
.Linit_scalar:
    movsd (%rcx), %xmm0
    vmulsd %xmm13, %xmm0, %xmm0
    movsd %xmm0, (%rcx)
    addq $8, %rcx
    decq %rsi
    jnz .Linit_scalar
.Linit_done:

    # ---- k-loop: for k=0..nk-1 ----
    xorq %rdx, %rdx          # k = 0
    movq %r12, %r10          # r10 = pointer to A row (A[i,0])
    movq %r9, %r8            # r8 = B base (we'll advance per k)

.Lk_loop:
    cmpq %r14, %rdx
    jge .Lnext_i

    # Load scalar a = alpha * A[i,k]
    movsd (%r10), %xmm0
    vmulsd %xmm12, %xmm0, %xmm0   # xmm0 = alpha * A[i,k]

    # broadcast into ymm0
    vbroadcastsd %xmm0, %ymm0

    # j loop (vector part, step 4)
    movq %r15, %rcx          # rcx = C row base
    movq %r8, %r9            # r9 = B[k,0] pointer
    movq %rbx, %rax          # rax = nj
    shrq $2, %rax
    testq %rax, %rax
    jz .Lk_tail

.Lj_vec:
    # load B[k,j..j+3] (contiguous)
    vmovupd (%r9), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    # load C[i,j..j+3]
    vmovupd (%rcx), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)

    addq $32, %r9
    addq $32, %rcx
    decq %rax
    jnz .Lj_vec

.Lk_tail:
    movq %rbx, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .Lk_done
.Lj_scalar:
    movsd (%r9), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    movsd (%rcx), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movsd %xmm2, (%rcx)
    addq $8, %r9
    addq $8, %rcx
    decq %rax
    jnz .Lj_scalar

.Lk_done:
    # advance A pointer by 1 (next k)
    addq $8, %r10
    # advance B pointer by nj*8 (to next row of B)
    movq %rbx, %rax
    shlq $3, %rax            # rax = nj*8
    addq %rax, %r8

    incq %rdx
    jmp .Lk_loop

.Lnext_i:
    # advance A row pointer: A += nk*8
    movq %r14, %rax
    shlq $3, %rax
    addq %rax, %r12

    # advance C row pointer: C += nj*8
    movq %rbx, %rax
    shlq $3, %rax
    addq %rax, %r15

    incq %r11
    jmp .Li_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemm, .-gemm
