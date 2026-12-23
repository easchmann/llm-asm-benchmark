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

    # Precompute constants
    movl $3, %eax
    imulq %r14, %rax      # rax = 3*n
    leaq (%rax,%r14,4), %rax  # rax = 7*n
    imulq %r14, %rax      # rax = 7*n*n
    salq $3, %rax         # rax = 56*n*n (stride_i bytes)
    movq %rax, %rbx       # rbx = stride_i (bytes)

    movl $3, %eax
    imulq %r14, %rax      # rax = 3*n
    imulq %r14, %rax      # rax = 3*n*n
    salq $3, %rax         # rax = 24*n*n (stride_i for k-loop)
    movq %rax, %r8        # r8 = stride_i_24 (bytes)

    movl $3, %eax
    imulq %r14, %rax      # rax = 3*n
    salq $3, %rax         # rax = 24*n (stride_j bytes)
    movq %rax, %r9        # r9 = stride_j (bytes)

    movq %r14, %rax
    salq $3, %rax         # rax = 8*n (stride_k bytes)
    movq %rax, %r10       # r10 = stride_k (bytes)

    # Constant 0.125 in xmm15
    movq $0x3fc0000000000000, %rax
    movq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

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
    # Base pointer for (i,j,1)
    movq %r12, %rax       # src base
    leaq (%rax,%rbx), %rax        # + i*stride_i
    leaq (%rax,%r9), %rax         # + j*stride_j
    leaq (%rax,%r10), %rax        # + 1*stride_k
    movq %rax, %rbp       # rbp = src base for k=1

    movq %r13, %rax       # dst base
    leaq (%rax,%rbx), %rax
    leaq (%rax,%r9), %rax
    leaq (%rax,%r10), %rax
    movq %rax, %r11       # r11 = dst base for k=1

    # Preload constant pointers
    # src_k_m1 = rbp - 8
    # src_k_p1 = rbp + 8
    # src_j_m1 = rbp - r9
    # src_j_p1 = rbp + r9
    # src_i_m1 = rbp - rbx
    # src_i_p1 = rbp + rbx

    # k loop
    movq $1, %rcx         # rcx = k
.k_loop:
    # Load center (i,j,k), (i,j,k+1), (i,j,k+2), (i,j,k+3)
    vmovupd (%rbp), %ymm0

    # k-1
    vmovupd -8(%rbp), %ymm1
    # k+1
    vmovupd 8(%rbp), %ymm2
    # D_k
    vaddpd %ymm1, %ymm2, %ymm3
    vsubpd %ymm0, %ymm3, %ymm3
    vsubpd %ymm0, %ymm3, %ymm3

    # j-1
    vmovupd (%rbp,%r9,1), %ymm1
    # j+1
    vmovupd (%rbp,%r9,2), %ymm2
    # D_j
    vaddpd %ymm1, %ymm2, %ymm4
    vsubpd %ymm0, %ymm4, %ymm4
    vsubpd %ymm0, %ymm4, %ymm4

    # i-1
    vmovupd (%rbp,%rbx,1), %ymm1
    # i+1
    vmovupd (%rbp,%rbx,2), %ymm2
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
    vmovupd %ymm3, (%r11)

    # Advance pointers
    addq $32, %rbp
    addq $32, %r11
    addq $4, %rcx

    # Check k < n-1
    movq %r14, %rax
    subq $1, %rax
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
