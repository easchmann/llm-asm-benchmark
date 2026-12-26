.section .rodata
.align 32
const_0_2:
    .double 0.2, 0.2, 0.2, 0.2
    .double 0.2, 0.2, 0.2, 0.2

.text
.align 16
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15         # tsteps
    movq %rsi, %rbp         # n
    movq %rdx, %r12         # A
    movq %rcx, %r13         # B

    # Precompute stride in bytes
    leaq (%rbp,%rbp,8), %r14
    salq $3, %r14           # r14 = n * 8

    # Broadcast 0.2 to ymm0
    vmovapd const_0_2(%rip), %ymm0

.L_tsteps_loop:
    # -------------------
    # A -> B
    # src = %r12 (A), dst = %r13 (B)
    # -------------------
    movq %r12, %rdi         # src base
    movq %r13, %rsi         # dst base
    call .L_kernel

    # -------------------
    # B -> A
    # src = %r13 (B), dst = %r12 (A)
    # -------------------
    movq %r13, %rdi
    movq %r12, %rsi
    call .L_kernel

    decq %r15
    jnz .L_tsteps_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.align 16
.L_kernel:
    # rdi = src base (double*)
    # rsi = dst base (double*)
    # rbp = n
    # r14 = stride_bytes
    # ymm0 = 0.2

    # ymm1 = 0.2
    vmovapd %ymm0, %ymm1

    movq $1, %rax           # i = 1
.L_i_loop:
    # pointers for row i-1, i, i+1
    leaq (%rdi,%r14,2), %r8     # row i-1  (i-1)*n
    leaq (%rdi,%r14), %r9       # row i
    leaq (%rdi), %r10           # row i+1  (actually rdi + 0? wait)
    # Correction: row i is at rdi + i*stride. We are iterating i.
    # Let's set base pointers for current i.
    # row i-1: rdi + (i-1)*stride
    # row i:   rdi + i*stride
    # row i+1: rdi + (i+1)*stride
    # We can maintain them incrementally.
    # At loop entry for i:
    # r8 = src + (i-1)*stride
    # r9 = src + i*stride
    # r10 = src + (i+1)*stride
    # r11 = dst + i*stride

    # Compute base offsets for this i
    imulq %r14, %rax, %r8       # r8 = i * stride
    leaq (%rdi,%r8), %r9        # r9 = src + i*stride (row i)
    leaq (%rdi,%r8,%r14), %r10  # r10 = src + (i+1)*stride (row i+1) -- wait, %r8 is i*stride. Need (i-1)*stride.
    # Better: maintain running pointers.
    # Let's restructure: initialize before i-loop.
    # Actually, let's just compute inside loop, it's only 3 muls/lea per row.
    # n is in rbp. stride in r14.
    # i in rax.
    # row i-1: (i-1)*stride
    # row i:   i*stride
    # row i+1: (i+1)*stride
    # dst row i: i*stride

    movq %rax, %rdx
    decq %rdx                   # i-1
    imulq %r14, %rdx, %r8       # r8 = (i-1)*stride
    imulq %r14, %rax, %r9       # r9 = i*stride
    leaq (%r9,%r14), %r10       # r10 = (i+1)*stride
    leaq (%rsi,%r9), %r11       # r11 = dst + i*stride

    addq %rdi, %r8              # r8 = src_row_im1
    addq %rdi, %r9              # r9 = src_row_i
    addq %rdi, %r10             # r10 = src_row_ip1

    movq $1, %rcx               # j = 1
    cmpq %rbp, %rcx
    jge .L_i_done               # n < 2? but n>=3

    # Check if we can vectorize (n-2 >= 4)
    movq %rbp, %rdx
    subq $2, %rdx               # n-2 (number of interior columns)
    cmpq $4, %rdx
    jl .L_scalar_row

.L_vector_row:
    # Vectorized loop: j from 1 to n-2, step 4
    # Process 4 doubles at a time
    # Need: center, left, right, up, down
    # center: row_i[j..j+3]
    # left:   row_i[j-1..j+2]
    # right:  row_i[j+1..j+4]
    # up:     row_im1[j..j+3]
    # down:   row_ip1[j..j+3]

    # j in rcx
    # limit: n-1 (exclusive upper bound for j)
    movq %rbp, %rdx
    decq %rdx                   # n-1
    subq $3, %rdx               # n-4, last j for full vector is n-4? 
    # j <= n-2. Vector loads 4 elements at j, j+1, j+2, j+3.
    # Max j = n-4. So loop while j <= n-4.
    # Condition: rcx <= rdx

.align 16
.L_vec_j_loop:
    # Load center (row_i, j)
    vmovupd (%r9,%rcx,8), %ymm2
    # Load left (row_i, j-1)
    leaq -8(%r9,%rcx,8), %r12
    vmovupd (%r12), %ymm3
    # Load right (row_i, j+1)
    leaq 8(%r9,%rcx,8), %r12
    vmovupd (%r12), %ymm4
    # Load up (row_im1, j)
    vmovupd (%r8,%rcx,8), %ymm5
    # Load down (row_ip1, j)
    vmovupd (%r10,%rcx,8), %ymm6

    # Sum: center + left + right + up + down
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm5, %ymm2, %ymm2
    vaddpd %ymm6, %ymm2, %ymm2

    # Multiply by 0.2
    vmulpd %ymm1, %ymm2, %ymm2

    # Store to dst
    vmovupd %ymm2, (%r11,%rcx,8)

    addq $4, %rcx
    cmpq %rdx, %rcx
    jle .L_vec_j_loop

    # Remainder scalar loop
    cmpq %rbp, %rcx
    jge .L_i_done
    decq %rbp
    cmpq %rbp, %rcx
    jge .L_i_done

.L_scalar_row:
    # Scalar loop for remainder or small n
    # rcx = j
    # Limit: n-1
    movq %rbp, %rdx
    decq %rdx           # n-1
.L_scalar_j_loop:
    # B[i*n+j] = 0.2 * (A[i*n+j] + A[i*n+j-1] + A[i*n+j+1] + A[(i+1)*n+j] + A[(i-1)*n+j])
    vmovsd (%r9,%rcx,8), %xmm2        # center
    vmovsd -8(%r9,%rcx,8), %xmm3      # left
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd 8(%r9,%rcx,8), %xmm3       # right
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd (%r8,%rcx,8), %xmm3        # up
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd (%r10,%rcx,8), %xmm3       # down
    vaddsd %xmm3, %xmm2, %xmm2

    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rcx,8)

    incq %rcx
    cmpq %rdx, %rcx
    jl .L_scalar_j_loop

.L_i_done:
    incq %rax
    cmpq %rbp, %rax
    jl .L_i_loop    # i < n-1? wait, i goes to n-2.
    # i starts at 1. Loop while i < n-1.
    # At end of loop, i = n-2. Next i = n-1. Stop.
    # So condition: rax < n-1?
    # rax is i. We want i <= n-2.
    # Loop condition: i < n-1.
    # rbp is n.
    # cmp rax, rbp-1? 
    leaq -1(%rbp), %rdx
    cmpq %rdx, %rax
    jl .L_i_loop

    ret

.size jacobi2d, .-jacobi2d
