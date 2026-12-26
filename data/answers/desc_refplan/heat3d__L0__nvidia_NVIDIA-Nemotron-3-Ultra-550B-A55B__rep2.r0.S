.section .rodata
.align 32
c_0_125:
    .double 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Allocate stack space for constants (keep 16-byte alignment)
    subq    $32, %rsp

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute 8*n
    movq    %rsi, %rax
    shlq    $3, %rax            # rax = 8*n
    movq    %rax, (%rsp)        # store 8*n

    # Compute vector_end = 1 + ((n-2) & -4)
    movq    %rsi, %rax
    subq    $2, %rax            # n-2
    andq    $-4, %rax           # (n-2) & -4
    addq    $1, %rax            # 1 + ...
    movq    %rax, 8(%rsp)       # store vector_end

    # Compute n-1
    movq    %rsi, %rax
    decq    %rax                # n-1
    movq    %rax, 16(%rsp)      # store n-1

    # r15 = 8*n*n = (8*n) * n
    movq    (%rsp), %rax        # 8*n
    imulq   %rsi, %rax
    movq    %rax, %r15          # plane size in bytes

    # Load constant 0.125 into ymm15 (vector) and xmm15 (scalar)
    vbroadcastsd c_0_125(%rip), %ymm15
    vmovsd      c_0_125(%rip), %xmm15

    # half_steps = 2 * tsteps
    shlq    $1, %rdi            # rdi = 2 * tsteps

    # rdx = source (initially A), rcx = dest (initially B)

.Lhalf_step_loop:
    # i loop from 1 to n-2
    movq    $1, %r8             # i = 1
.Li_loop:
    cmpq    16(%rsp), %r8       # compare i with n-1
    jge     .Li_loop_end

    # Compute base pointers for current i-plane
    movq    %r8, %rax
    imulq   %r15, %rax          # i * plane_size
    addq    %rdx, %rax          # source + i * plane_size -> rax (source i-plane base)
    movq    %r8, %r14
    imulq   %r15, %r14
    addq    %rcx, %r14          # dest + i * plane_size -> r14 (dest i-plane base)

    # j loop from 1 to n-2
    movq    $1, %r9             # j = 1
    movq    (%rsp), %r10        # 8*n
    addq    %r10, %rax          # source line for j=1
    addq    %r10, %r14          # dest line for j=1

.Lj_loop:
    cmpq    16(%rsp), %r9       # compare j with n-1
    jge     .Lj_loop_end

    # Compute neighbor line pointers for current (i,j)
    # rbx = i-1 line (source)
    movq    %rax, %rbx
    subq    %r15, %rbx
    # rbp = i+1 line (source)
    movq    %rax, %rbp
    addq    %r15, %rbp
    # r12 = j-1 line (source)
    leaq    (%rax,%rsi,8), %r12 # rax - 8*n? Wait: j-1 line is rax - 8*n.
    # Actually leaq (%rax,%rsi,8) is rax + 8*n. We need subtraction.
    # Use leaq -8*n(%rax) but n is in rsi. We can do leaq (%rax,%rsi,8) for addition.
    # For subtraction: leaq -8*n(%rax) is not directly encodable with variable n.
    # We'll compute using sub.
    movq    %rax, %r12
    subq    %r10, %r12          # r12 = rax - 8*n (j-1 line)
    # r13 = j+1 line (source)
    movq    %rax, %r13
    addq    %r10, %r13          # r13 = rax + 8*n (j+1 line)

    # k loop
    movq    $1, %r10            # k = 1
    movq    8(%rsp), %r11       # vector_end

.Lk_vector_loop:
    cmpq    %r11, %r10
    jge     .Lk_scalar_loop

    # Vectorized computation for 4 doubles
    # ymm0 = center
    vmovupd (%rax,%r10,8), %ymm0
    # ymm5 = 2*center
    vmovupd %ymm0, %ymm5
    vaddpd  %ymm5, %ymm5, %ymm5

    # d_k = (k+1) + (k-1) - 2*center
    vmovupd 8(%rax,%r10,8), %ymm1   # k+1
    vmovupd -8(%rax,%r10,8), %ymm2  # k-1
    vaddpd  %ymm2, %ymm1, %ymm1
    vsubpd  %ymm5, %ymm1, %ymm1     # d_k

    # d_i = (i-1) + (i+1) - 2*center
    vmovupd (%rbx,%r10,8), %ymm2    # i-1
    vmovupd (%rbp,%r10,8), %ymm3    # i+1
    vaddpd  %ymm3, %ymm2, %ymm2
    vsubpd  %ymm5, %ymm2, %ymm2     # d_i

    # d_j = (j-1) + (j+1) - 2*center
    vmovupd (%r12,%r10,8), %ymm3    # j-1
    vmovupd (%r13,%r10,8), %ymm4    # j+1
    vaddpd  %ymm4, %ymm3, %ymm3
    vsubpd  %ymm5, %ymm3, %ymm3     # d_j

    # Multiply by 0.125
    vmulpd  %ymm15, %ymm1, %ymm1    # 0.125 * d_k
    vmulpd  %ymm15, %ymm2, %ymm2    # 0.125 * d_i
    vmulpd  %ymm15, %ymm3, %ymm3    # 0.125 * d_j

    # Sum: ((d_i + d_j) + d_k) + center
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1

    # Store result
    vmovupd %ymm1, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lk_vector_loop

.Lk_scalar_loop:
    cmpq    16(%rsp), %r10      # compare k with n-1
    jge     .Lj_loop_continue

    # Scalar computation for one double
    vmovsd  (%rax,%r10,8), %xmm0        # center
    vmovsd  8(%rax,%r10,8), %xmm1       # k+1
    vmovsd  -8(%rax,%r10,8), %xmm2      # k-1
    vmovsd  (%rbx,%r10,8), %xmm3        # i-1
    vmovsd  (%rbp,%r10,8), %xmm4        # i+1
    vmovsd  (%r12,%r10,8), %xmm5        # j-1
    vmovsd  (%r13,%r10,8), %xmm6        # j+1

    # 2*center
    vaddsd  %xmm0, %xmm0, %xmm7

    # d_k = k+1 + k-1 - 2*center
    vaddsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm7, %xmm1, %xmm1

    # d_i = i-1 + i+1 - 2*center
    vaddsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm7, %xmm3, %xmm3

    # d_j = j-1 + j+1 - 2*center
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5

    # Multiply by 0.125
    vmulsd  %xmm15, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm5, %xmm5

    # Sum
    vaddsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1

    # Store
    vmovsd  %xmm1, (%r14,%r10,8)

    incq    %r10
    jmp     .Lk_scalar_loop

.Lj_loop_continue:
    # Advance to next j line
    movq    (%rsp), %r10        # 8*n
    addq    %r10, %rax
    addq    %r10, %r14
    incq    %r9
    jmp     .Lj_loop

.Lj_loop_end:
    incq    %r8
    jmp     .Li_loop

.Li_loop_end:
    # Swap source and dest
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    decq    %rdi
    jnz     .Lhalf_step_loop

    # Epilogue
    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
