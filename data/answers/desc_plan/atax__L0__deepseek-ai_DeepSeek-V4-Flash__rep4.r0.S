.globl atax
.type atax, @function

atax:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %rbx          # m
    movq %rsi, %rbp          # n
    movq %rdx, %r12          # A
    movq %rcx, %r13          # x
    movq %r8, %r14           # y
    movq %r9, %r15           # tmp

    # Zero y[0..n-1]
    xorl %eax, %eax
    movq %rbp, %rcx
    testq %rcx, %rcx
    jz .Lzero_done
    xorps %xmm0, %xmm0
.Lzero_loop:
    movsd %xmm0, (%r14,%rax,8)
    incq %rax
    decq %rcx
    jnz .Lzero_loop
.Lzero_done:

    # Outer loop for i = 0 to m-1
    xorl %esi, %esi          # i = 0
.Louter:
    cmpq %rbx, %rsi
    jge .Lend

    # Compute tmp[i] = sum_j A[i*n+j] * x[j]
    # Use vector accumulation with ymm0
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rbp, %rcx          # j
    movq %r12, %rdi          # row_ptr = A
    # We'll increment rdi by 8 each step

    # Vector loop: main part (4 at a time)
    movq %rbp, %rax
    andq $-4, %rax           # rax = (n//4)*4
    xorl %edx, %edx          # j = 0
.Ltmp_vec:
    cmpq %rax, %rdx
    jge .Ltmp_tail
    vmovupd (%rdi,%rdx,8), %ymm1
    vmovupd (%r13,%rdx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rdx
    jmp .Ltmp_vec

.Ltmp_tail:
    # Scalar tail
    vmovapd %ymm0, %ymm0     # just to keep value
    # horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # tail scalar for j from rax..n-1
    movq %rax, %rdx
.Ltmp_scalar_tail:
    cmpq %rbp, %rdx
    jge .Ltmp_done
    movsd (%rdi,%rdx,8), %xmm1
    mulsd (%r13,%rdx,8), %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    jmp .Ltmp_scalar_tail

.Ltmp_done:
    movsd %xmm0, (%r15,%rsi,8)   # tmp[i] = scalar

    # Second inner loop: y[j] += A[i*n+j] * tmp[i]
    movq %rbp, %rcx
    movq %r12, %rdi
    movsd (%r15,%rsi,8), %xmm0
    vbroadcastsd %xmm0, %ymm1

    # Vector part
    movq %rbp, %rax
    andq $-4, %rax
    xorl %edx, %edx
.Ly_vec:
    cmpq %rax, %rdx
    jge .Ly_tail
    vmovupd (%rdi,%rdx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r14,%rdx,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rdx,8)
    addq $4, %rdx
    jmp .Ly_vec

.Ly_tail:
    # Scalar tail
    movq %rax, %rdx
.Ly_scalar_tail:
    cmpq %rbp, %rdx
    jge .Ly_done
    movsd (%rdi,%rdx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd (%r14,%rdx,8), %xmm2
    movsd %xmm2, (%r14,%rdx,8)
    incq %rdx
    jmp .Ly_scalar_tail

.Ly_done:
    # Move A pointer to next row: A + n*8
    imulq $8, %rbp, %rax
    addq %rax, %r12

    incq %rsi
    jmp .Louter

.Lend:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size atax, .-atax
