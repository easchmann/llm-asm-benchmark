    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # align stack

    movq %rdi, %r12         # n
    movq %rsi, %r13         # L
    movq %rdx, %r14         # x
    movq %rcx, %r15         # y

    # Zero the output array
    xorl %eax, %eax
    movq %r12, %rcx
    rep stosq                # but need to set rdi to y first
    movq %r15, %rdi
    xorl %eax, %eax
    movq %r12, %rcx
    rep stosq                # zero y[0..n-1]

    # For each i from 0 to n-1:
    #   y[i] = sum_{j=0..i} L[i*n+j] * x[j]

    xorl %ebx, %ebx          # row index i = 0
.Lrow_loop:
    cmpq %r12, %rbx
    jge .Ldone

    # Compute pointer to L[i*n + 0]
    movq %rbx, %rax
    imulq %r12, %rax        # rax = i*n
    leaq (%r13,%rax,8), %r8 # r8 = L + i*n*8 (double)

    # Vectorized dot product for j=0..i (lower triangular)
    # We'll accumulate in ymm0 (partial sums)
    xorl %ecx, %ecx          # j = 0
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    # Handle j in blocks of 4 (AVX2 has 4 doubles per ymm)
.Linn_loop:
    leaq (%rcx,%rbx,1), %rdx
    incq %rdx
    cmpq %rdx, %r12          # if (i+1) - (j+4) < 0 then done
    jl .Ltail

    vmovupd (%r8,%rcx,8), %ymm2    # L[i*n+j .. j+3]
    vmovupd (%r14,%rcx,8), %ymm3    # x[j..j+3]
    vmulpd %ymm3, %ymm2, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    addq $4, %rcx
    jmp .Linn_loop

.Ltail:
    # Handle remaining elements scalar
.Ltail_loop:
    cmpq %rbx, %rcx          # while j <= i
    jg .Lstore

    movsd (%r8,%rcx,8), %xmm2    # L[i*n+j]
    movsd (%r14,%rcx,8), %xmm3    # x[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0             # accumulate in low double

    incq %rcx
    jmp .Ltail_loop

.Lstore:
    # y[i] = sum of ymm0 (and possibly ymm1 if unrolled more)
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovsd %xmm0, (%r15,%rbx,8)    # store result

    incq %rbx                      # next row
    jmp .Lrow_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size trmv, .-trmv
