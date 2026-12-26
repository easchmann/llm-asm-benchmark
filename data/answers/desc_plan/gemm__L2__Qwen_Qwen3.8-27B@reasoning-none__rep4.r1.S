.text
.globl gemm
.type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
#
# System V x86-64 calling convention:
# rdi: ni
# rsi: nj
# rdx: nk
# xmm0: alpha
# xmm1: beta
# rcx: C
# r8:  A
# r9:  B

gemm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11
    pushq %r12
    subq $8, %rsp  # align stack to 16 bytes (rbp + 6 pushes = 56 + 8 = 64, wait.
    # Let's count:
    # push rbp: 8
    # push rbx: 8
    # push r12: 8
    # push r13: 8
    # push r14: 8
    # push r15: 8
    # push r10: 8
    # push r11: 8
    # Total 8 * 8 = 64.
    # At entry, RSP was 16-byte aligned? No, after call, RSP is 16-8=8 mod 16.
    # Pushing 8 registers makes it 8 + 64 = 72 mod 16 = 8.
    # So we need to subtract 8 more to align.
    # Wait, standard prologue:
    # call pushes return address (RSP = 8 mod 16).
    # push rbp (RSP = 0 mod 16? No, 8+8=16=0).
    # If I push 7 more registers (rbx, r12-r15, r10, r11), that's 56 bytes.
    # 16 + 56 = 72 = 8 mod 16.
    # So yes, subq $8, %rsp is correct.

    # Save arguments to callee-saved registers
    movq %rdi, %r12   # r12 = ni
    movq %rsi, %r13   # r13 = nj
    movq %rdx, %r14   # r14 = nk
    vmovsd %xmm0, %xmm15  # xmm15 = alpha
    vmovsd %xmm1, %xmm14  # xmm14 = beta
    movq %rcx, %r15   # r15 = C base
    movq %r8, %r10    # r10 = A base
    movq %r9, %r11    # r11 = B base

    # Loop counters
    # rbx = i (row index)
    # r8 = j (col block index)
    # rdi = k (dot product index)
    # r9 = A_row_ptr (A + i*nk*8)
    # rax = C_row_ptr (C + i*nj*8)
    # rcx = temp for calculations

    xorl %ebx, %ebx   # i = 0
.Lloop_i:
    cmpq %r12, %rbx
    jge .Lend_i

    # Calculate A row pointer: A + i * nk * 8
    movq %r14, %rcx
    imulq %rbx, %rcx      # rcx = i * nk
    leaq (%r10,%rcx,8), %r9  # r9 = A + i*nk*8

    # Calculate C row pointer: C + i * nj * 8
    movq %r13, %rcx
    imulq %rbx, %rcx      # rcx = i * nj
    leaq (%r15,%rcx,8), %rax  # rax = C + i*nj*8

    # Middle loop: j blocks
    xorl %eax, %eax       # Use rax for j? No, rax is C_row_ptr.
    # Need a register for j. Let's use r8.
    # But r8 was A. It is free now? No, A base is r10.
    # r8 is free.
    xorl %e8, %e8          # j = 0

.Lloop_j_block:
    cmpq %r13, %r8
    jge .Lend_j_block

    # Check if we can do a full vector block (4 columns)
    movq %r13, %rcx
    subq %r8, %rcx         # rcx = nj - j
    cmpq $4, %rcx
    jl .Ltail_j

    # Vector block: process 4 columns starting at j
    # Zero accumulator ymm0
    vxorpd %ymm0, %ymm0, %ymm0

    # Inner loop: k
    xorl %edi, %edi        # k = 0
.Lloop_k_vec:
    cmpq %r14, %rdi
    jge .Lend_k_vec

    # Load a = A[i][k]
    # A ptr = r9 + k*8
    # Broadcast a to ymm2
    vbroadcastsd (%r9,%rdi,8), %ymm2

    # Load b_vec = B[k][j:j+4]
    # B ptr = B + (k * nj + j) * 8
    # k = rdi, nj = r13, j = r8
    movq %r13, %rcx
    imulq %rdi, %rcx       # rcx = k * nj
    addq %r8, %rcx          # rcx = k * nj + j
    leaq (%r11,%rcx,8), %r10 # r10 = B ptr (temporarily overwrite A base? No, A base is r10)
    # Conflict: r10 is A base.
    # Let's use a different register.
    # We have r9 (A row), rax (C row), r11 (B base).
    # We need a temp pointer.
    # r15 is C base.
    # rbx is i.
    # r12 is ni.
    # r13 is nj.
    # r14 is nk.
    # rdi is k.
    # r8 is j.
    # rcx is temp.
    # rdx is free.
    # Let's use rdx.

    movq %r13, %rcx
    imulq %rdi, %rcx       # rcx = k * nj
    addq %r8, %rcx          # rcx = k * nj + j
    leaq (%r11,%rcx,8), %rdx # rdx = B ptr

    # Load 4 doubles from B
    vmovupd %ymm1, (%rdx)

    # Multiply
    vmulpd %ymm2, %ymm1, %ymm1
    # ymm1 = a * b_vec

    # Accumulate
    vaddpd %ymm1, %ymm0, %ymm0

    incq %rdi
    jmp .Lloop_k_vec

.Lend_k_vec:
    # ymm0 has sum_k (a_k * b_k_vec)
    # Finalize: C[i][j:j+4] = alpha * ymm0 + beta * C[i][j:j+4]

    # C ptr = C_row_ptr + j*8
    # rax is C_row_ptr.
    leaq (%rax,%r8,8), %rdx  # rdx = C ptr

    # Load C
    vmovupd %ymm1, (%rdx)

    # Multiply C by beta
    vmulpd %xmm14, %ymm1, %ymm1

    # Multiply acc by alpha
    vmulpd %xmm15, %ymm0, %ymm0

    # Add
    vaddpd %ymm1, %ymm0, %ymm0

    # Store
    vmovupd %ymm0, (%rdx)

    addq $4, %r8
    jmp .Lloop_j_block

.Ltail_j:
    # Handle remaining nj - j columns (1, 2, or 3)
    # We process them one by one or in small vectors.
    # For simplicity, process one by one.
    # j is in r8.
.Ltail_j_scalar:
    cmpq %r13, %r8
    jge .Lend_j_block

    # Accumulator for 1 column
    vxorpd %xmm0, %xmm0, %xmm0

    # Inner loop: k
    xorl %edi, %edi
.Lloop_k_scalar:
    cmpq %r14, %rdi
    jge .Lend_k_scalar

    # a = A[i][k]
    # Use scalar load
    movsd (%r9,%rdi,8), %xmm2

    # b = B[k][j]
    # B ptr = B + (k * nj + j) * 8
    movq %r13, %rcx
    imulq %rdi, %rcx
    addq %r8, %rcx
    leaq (%r11,%rcx,8), %rdx

    movsd (%rdx), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rdi
    jmp .Lloop_k_scalar

.Lend_k_scalar:
    # Finalize: C[i][j] = alpha * xmm0 + beta * C[i][j]
    leaq (%rax,%r8,8), %rdx  # rdx = C ptr

    movsd (%rdx), %xmm1
    vmulsd %xmm14, %xmm1, %xmm1  # beta * C
    vmulsd %xmm15, %xmm0, %xmm0  # alpha * acc
    vaddsd %xmm1, %xmm0, %xmm0

    movsd %xmm0, (%rdx)

    addq $1, %r8
    jmp .Ltail_j_scalar

.Lend_j_block:
    addq $1, %rbx
    jmp .Lloop_i

.Lend_i:
    # Restore stack
    addq $8, %rsp
    popq %r12
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
