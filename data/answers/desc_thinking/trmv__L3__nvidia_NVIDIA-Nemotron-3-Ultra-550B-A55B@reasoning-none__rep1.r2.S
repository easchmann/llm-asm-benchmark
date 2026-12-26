.section .text
.balign 32
.globl trmv
.type trmv, @function
trmv:
    # RDI = n (int64)
    # RSI = L (const double *)
    # RDX = x (const double *)
    # RCX = y (double *)

    testq %rdi, %rdi
    jle .Lreturn

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save parameters in callee-saved registers
    movq %rdi, %rbx     # n
    movq %rsi, %r12     # L
    movq %rdx, %r13     # x
    movq %rcx, %r14     # y

    # row_stride = n * 8 (bytes per row)
    movq %rbx, %r15
    shlq $3, %r15       # r15 = n * 8

    xorq %rax, %rax     # i = 0 (row index)

.Louter_loop:
    # Remaining rows
    movq %rbx, %rdi
    subq %rax, %rdi     # rdi = n - i

    # Process 4 rows at a time if possible
    cmpq $4, %rdi
    jl .Lscalar_row_loop

    # ===== Vectorized 4-row block =====
    vxorpd %ymm0, %ymm0, %ymm0   # acc0 for row i
    vxorpd %ymm1, %ymm1, %ymm1   # acc1 for row i+1
    vxorpd %ymm2, %ymm2, %ymm2   # acc2 for row i+2
    vxorpd %ymm3, %ymm3, %ymm3   # acc3 for row i+3

    xorq %rdx, %rdx     # j = 0 (column index)
.Lvec_col_loop:
    # Load 4 elements of x[j..j+3]
    vmovupd (%r13,%rdx,8), %ymm4

    # Row i: L[i*n + j]
    movq %rax, %rdi
    addq %rdx, %rdi                 # rdi = i + j
    vmovupd (%r12,%rdi,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    # Row i+1: L[(i+1)*n + j] = L[i*n + j + row_stride]
    addq %r15, %rdi                 # rdi = i + j + row_stride/8
    vmovupd (%r12,%rdi,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    # Row i+2: L[(i+2)*n + j] = L[i*n + j + 2*row_stride]
    addq %r15, %rdi
    vmovupd (%r12,%rdi,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # Row i+3: L[(i+3)*n + j] = L[i*n + j + 3*row_stride]
    addq %r15, %rdi
    vmovupd (%r12,%rdi,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    addq $4, %rdx
    cmpq %rbx, %rdx
    jne .Lvec_col_loop

    # Horizontal reduction of each accumulator (4 elements each)
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm3, %ymm3, %ymm3
    vhaddpd %ymm3, %ymm3, %ymm3

    # Store results for rows i, i+1, i+2, i+3
    vmovq %xmm0, (%r14,%rax,8)
    leaq 1(%rax), %rdi
    vmovq %xmm1, (%r14,%rdi,8)
    leaq 2(%rax), %rdi
    vmovq %xmm2, (%r14,%rdi,8)
    leaq 3(%rax), %rdi
    vmovq %xmm3, (%r14,%rdi,8)

    addq $4, %rax
    jmp .Louter_loop

.Lscalar_row_loop:
    # Process remaining rows one at a time
    testq %rdi, %rdi
    jle .Lreturn

    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rdx, %rdx
.Lscalar_col_loop:
    cmpq %rbx, %rdx
    jge .Lscalar_store
    movq %rax, %rdi
    addq %rdx, %rdi
    movsd (%r13,%rdx,8), %xmm1
    mulsd (%r12,%rdi,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    jmp .Lscalar_col_loop

.Lscalar_store:
    movsd %xmm0, (%r14,%rax,8)
    incq %rax
    decq %rdi
    jmp .Lscalar_row_loop

.Lreturn:
    vzeroupper
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size trmv, .-trmv
