    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # rsp is now 8 (return addr) + 5*8 = 48, misaligned by 8
    subq $8, %rsp          # align to 16

    # Move arguments to callee-saved registers
    movq %rdi, %rbx        # rbx = m
    movq %rsi, %r12        # r12 = n
    movq %rdx, %r13        # r13 = A base
    movq %rcx, %r14        # r14 = x base
    movq %r8,  %r15        # r15 = y base
    movq %r9,  0(%rsp)     # store tmp base in our stack slot

    # Step A: zero y[0..n-1]
    xorl %eax, %eax
    vxorps %ymm0, %ymm0, %ymm0
    movq %r12, %rcx        # rcx = n
    movq %r15, %rdi        # rdi = y base
    testq %rcx, %rcx
    jz .Lzero_done
    
    # vector part: process n/4 chunks of 4
    movq %rcx, %rsi
    shrq $2, %rsi          # rsi = n/4
    testq %rsi, %rsi
    jz .Lzero_scalar_loop
.Lzero_vec_loop:
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    decq %rsi
    jnz .Lzero_vec_loop

.Lzero_scalar_loop:
    # remainder: n % 4
    movq %r12, %rsi
    andq $3, %rsi
    testq %rsi, %rsi
    jz .Lzero_done
.Lzero_rem_loop:
    movsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rsi
    jnz .Lzero_rem_loop
.Lzero_done:

    # Step B: main i-loop
    xorl %r8d, %r8d        # r8 = i = 0
.Li_loop:
    cmpq %rbx, %r8
    jge .Li_done

    # Compute row pointer: A + i*n*8
    movq %r8, %rax
    imulq %r12, %rax       # rax = i*n
    shlq $3, %rax          # rax = i*n*8
    leaq (%r13,%rax), %rdi # rdi = row_ptr

    # tmp[i] = 0.0
    movq 0(%rsp), %rsi     # rsi = tmp base
    vxorps %xmm1, %xmm1, %xmm1
    movsd %xmm1, (%rsi,%r8,8)

    # Inner loop: tmp[i] += A[i][j] * x[j]
    # We'll accumulate in ymm2, then reduce
    vxorps %ymm2, %ymm2, %ymm2   # accumulator = 0
    movq %r12, %rcx        # n
    xorl %r10d, %r10d      # j = 0

    # vector part
    movq %rcx, %r9
    shrq $2, %r9           # r9 = n/4
    testq %r9, %r9
    jz .Ltmp_scalar
.Ltmp_vec_loop:
    vmovupd (%rdi,%r10,8), %ymm3
    vmovupd (%r14,%r10,8), %ymm4
    vfmadd231pd %ymm3, %ymm4, %ymm2
    addq $4, %r10
    decq %r9
    jnz .Ltmp_vec_loop

    # horizontal reduce ymm2 -> xmm2[0]
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vmovddup %xmm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    movsd %xmm2, (%rsi,%r8,8)   # store partial sum

.Ltmp_scalar:
    movq %r12, %r9
    andq $3, %r9
    testq %r9, %r9
    jz .Ltmp_done
.Ltmp_rem_loop:
    movsd (%rdi,%r10,8), %xmm3
    movsd (%r14,%r10,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd (%rsi,%r8,8), %xmm3
    movsd %xmm3, (%rsi,%r8,8)
    incq %r10
    decq %r9
    jnz .Ltmp_rem_loop
.Ltmp_done:

    # Now update y: y[j] += A[i][j] * tmp[i]
    movsd (%rsi,%r8,8), %xmm0
    vbroadcastsd %xmm0, %ymm5   # ymm5 = tmp[i] in all lanes

    movq %r12, %rcx
    xorl %r10d, %r10d      # j = 0

    # vector part
    movq %rcx, %r9
    shrq $2, %r9
    testq %r9, %r9
    jz .Ly_scalar
.Ly_vec_loop:
    vmovupd (%r15,%r10,8), %ymm6
    vmovupd (%rdi,%r10,8), %ymm7
    vfmadd231pd %ymm5, %ymm7, %ymm6
    vmovupd %ymm6, (%r15,%r10,8)
    addq $4, %r10
    decq %r9
    jnz .Ly_vec_loop

.Ly_scalar:
    movq %r12, %r9
    andq $3, %r9
    testq %r9, %r9
    jz .Ly_done
.Ly_rem_loop:
    movsd (%r15,%r10,8), %xmm1
    movsd (%rdi,%r10,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r15,%r10,8)
    incq %r10
    decq %r9
    jnz .Ly_rem_loop
.Ly_done:

    incq %r8
    jmp .Li_loop
.Li_done:

    # epilogue
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size atax, .-atax
