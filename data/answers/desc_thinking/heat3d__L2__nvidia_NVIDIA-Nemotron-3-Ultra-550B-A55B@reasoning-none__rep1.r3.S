.section .text
.balign 32
.global heat3d
.type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# RDI = tsteps
# RSI = n
# RDX = A
# RCX = B

heat3d:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r15       # r15 = tsteps
    movq %rsi, %r14       # r14 = n
    movq %rdx, %r12       # r12 = A
    movq %rcx, %r13       # r13 = B

    # Precompute stride constants in elements
    # stride_i = 7 * n * n
    movq %r14, %rax       # n
    imulq %r14, %rax      # n*n
    leaq (%rax,%rax,2), %rbx  # 3*n*n
    addq %rax, %rbx       # 4*n*n
    addq %rax, %rbx       # 5*n*n
    addq %rax, %rbx       # 6*n*n
    addq %rax, %rbx       # 7*n*n
    movq %rbx, %r8        # r8 = stride_i_el

    # stride_i_3 = 3 * n * n (for 3-plane offsets)
    movq %r14, %rax
    imulq %r14, %rax      # n*n
    leaq (%rax,%rax,2), %r9   # 3*n*n
    movq %r9, %r9         # r9 = stride_i_3_el

    # stride_j = n * n
    movq %r14, %rax
    imulq %r14, %rax      # n*n
    movq %rax, %r10       # r10 = n*n (stride_j in elements)

    # stride_k = n
    movq %r14, %r11       # r11 = n (stride_k in elements)

    # Constant 0.125 in ymm15 (broadcast)
    vmovq $0x3fc0000000000000, %xmm0
    vbroadcastsd %xmm0, %ymm15

    # Main time step loop
.time_loop:
    # SWAP: r12 <-> r13 (A <-> B)
    movq %r12, %rax
    movq %r13, %r12
    movq %rax, %r13

    # r12 = src, r13 = dst
    # Outer loop i = 1 to n-2
    movq $1, %rdi         # rdi = i
.i_loop:
    # Middle loop j = 1 to n-2
    movq $1, %rsi         # rsi = j
.j_loop:
    # Inner loop k = 1 to n-2, vectorized by 4
    # Base pointer for (i,j,1) in elements
    movq %r12, %rax       # src base
    leaq (%rax,%rbx), %rax        # + i*stride_i
    leaq (%rax,%r10), %rax        # + j*stride_j
    leaq (%rax,%r11), %rax        # + 1*stride_k
    movq %rax, %rbp       # rbp = src base for k=1 (elements)

    movq %r13, %rax       # dst base
    leaq (%rax,%rbx), %rax
    leaq (%rax,%r10), %rax
    leaq (%rax,%r11), %rax
    movq %rax, %rdx       # rdx = dst base for k=1 (elements)

    # k loop
    movq $1, %rcx         # rcx = k
    movq %r14, %rax
    subq $1, %rax         # rax = n-1 (loop bound)
.k_loop:
    # Convert element offsets to byte offsets
    leaq (,%rbp,8), %rax      # src base bytes
    leaq (,%rdx,8), %rsi      # dst base bytes

    # Load center (i,j,k), (i,j,k+1), (i,j,k+2), (i,j,k+3)
    vmovupd (%rax), %ymm0

    # k-1
    vmovupd -8(%rax), %ymm1
    # k+1
    vmovupd 8(%rax), %ymm2
    # D_k = center_{k-1} + center_{k+1} - 2*center
    vaddpd %ymm1, %ymm2, %ymm3
    vsubpd %ymm0, %ymm3, %ymm3
    vsubpd %ymm0, %ymm3, %ymm3

    # j-1: offset -stride_j elements = -n*n elements
    leaq (%rbp,%r10), %rdi      # rdi = base + n*n (elements)
    subq %r10, %rdi             # rdi = base - n*n (elements)
    leaq (,%rdi,8), %rdi        # rdi = bytes
    vmovupd (%rdi), %ymm1
    # j+1: offset +stride_j elements = +n*n elements
    leaq (%rbp,%r10), %rdi      # rdi = base + n*n (elements)
    leaq (,%rdi,8), %rdi        # rdi = bytes
    vmovupd (%rdi), %ymm2
    # D_j
    vaddpd %ymm1, %ymm2, %ymm4
    vsubpd %ymm0, %ymm4, %ymm4
    vsubpd %ymm0, %ymm4, %ymm4

    # i-1: offset -stride_i elements = -7*n*n elements
    leaq (%rbp,%rbx), %rdi      # rdi = base + 7*n*n (elements)
    subq %rbx, %rdi             # rdi = base - 7*n*n (elements)
    leaq (,%rdi,8), %rdi        # rdi = bytes
    vmovupd (%rdi), %ymm1
    # i+1: offset +stride_i elements = +7*n*n elements
    leaq (%rbp,%rbx), %rdi      # rdi = base + 7*n*n (elements)
    leaq (,%rdi,8), %rdi        # rdi = bytes
    vmovupd (%rdi), %ymm2
    # D_i
    vaddpd %ymm1, %ymm2, %ymm5
    vsubpd %ymm0, %ymm5, %ymm5
    vsubpd %ymm0, %ymm5, %ymm5

    # Sum D_i + D_j + D_k
    vaddpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm5, %ymm3, %ymm3

    # Scale by 0.125
    vmulpd %ymm15, %ymm3, %ymm3

    # Add center
    vaddpd %ymm0, %ymm3, %ymm3

    # Store
    vmovupd %ymm3, (%rsi)

    # Advance element pointers by 4
    addq $4, %rbp
    addq $4, %rdx
    addq $4, %rcx

    # Check k < n-1
    cmpq %rax, %rcx
    jl .k_loop

    # Next j
    addq $1, %rsi
    cmpq %rax, %rsi
    jl .j_loop

    # Next i
    addq $1, %rdi
    cmpq %rax, %rdi
    jl .i_loop

    # Decrement tsteps
    decq %r15
    jnz .time_loop

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size heat3d, .-heat3d
