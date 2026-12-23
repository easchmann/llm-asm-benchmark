.globl heat3d
.text

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp              # align stack

    # Save arguments in callee-saved registers
    movq %rdi, %r15          # r15 = tsteps (loop counter)
    movq %rsi, %r14          # r14 = n
    movq %rdx, %rbx          # rbx = A base pointer
    movq %rcx, %r12          # r12 = B base pointer

    # Precompute strides
    # r13 = n*8 (j-stride in bytes)
    movq %r14, %r13
    shlq $3, %r13            # r13 = n*8
    # rsi = n*n*8 (i-stride in bytes)
    movq %r14, %rsi
    imulq %r14, %rsi
    shlq $3, %rsi            # rsi = n*n*8

    # We'll use:
    #   r8  = i counter (1..n-2)
    #   r9  = j counter (1..n-2)
    #   r10 = k counter
    #   r11 = temporary
    #   r13 = n*8 (j stride)
    #   rsi = n*n*8 (i stride)

    # Outer tsteps loop
.Ltloop:
    testq %r15, %r15
    jz .Ldone

    # ================= Phase 1: B = f(A) =================
    movq $1, %r8             # i = 1
    # limit i,j: n-2
    movq %r14, %rdi
    subq $2, %rdi            # rdi = n-2

.Lphase1_i_loop:
    cmpq %rdi, %r8
    jg .Lphase1_done

    movq $1, %r9             # j = 1

.Lphase1_j_loop:
    cmpq %rdi, %r9
    jg .Lphase1_j_done

    # Compute base offset for (i,j): ((i*n + j)*n)*8
    movq %r8, %rax
    imulq %r14, %rax         # i*n
    addq %r9, %rax           # i*n + j
    imulq %r14, %rax         # (i*n+j)*n
    shlq $3, %rax            # *8 bytes

    # Check if we can vectorize: need at least 4 interior k values
    # i.e., n-2 >= 4  ->  n >= 6
    movq %r14, %rdx
    subq $6, %rdx
    js .Lphase1_scalar_only   # if n < 6, go directly to scalar

    # Vectorized k loop: k = 1, step 4, while k+3 <= n-2
    movq $1, %r10            # k = 1
    movq %r14, %rcx
    subq $5, %rcx            # rcx = n-5 (last k for vector)

.Lphase1_vec_loop:
    cmpq %rcx, %r10
    jg .Lphase1_vec_done

    # Base address for A[i][j][k]: rbx + rax + k*8
    leaq (%rbx,%rax), %r11

    # Load A[i][j][k..k+3] -> ymm0
    vmovupd (%r11,%r10,8), %ymm0

    # A[i+1][j][k..k+3] -> ymm1
    movq %r8, %rdx
    incq %rdx                # i+1
    imulq %r14, %rdx
    addq %r9, %rdx
    imulq %r14, %rdx
    shlq $3, %rdx
    leaq (%rbx,%rdx), %rsi
    vmovupd (%rsi,%r10,8), %ymm1

    # A[i-1][j][k..k+3] -> ymm2
    movq %r8, %rdx
    decq %rdx                # i-1
    imulq %r14, %rdx
    addq %r9, %rdx
    imulq %r14, %rdx
    shlq $3, %rdx
    leaq (%rbx,%rdx), %rsi
    vmovupd (%rsi,%r10,8), %ymm2

    # A[i][j+1][k..k+3] -> ymm3
    movq %r9, %rdx
    incq %rdx                # j+1
    movq %r8, %r11
    imulq %r14, %r11
    addq %rdx, %r11
    imulq %r14, %r11
    shlq $3, %r11
    leaq (%rbx,%r11), %rsi
    vmovupd (%rsi,%r10,8), %ymm3

    # A[i][j-1][k..k+3] -> ymm4
    movq %r9, %rdx
    decq %rdx                # j-1
    movq %r8, %r11
    imulq %r14, %r11
    addq %rdx, %r11
    imulq %r14, %r11
    shlq $3, %r11
    leaq (%rbx,%r11), %rsi
    vmovupd (%rsi,%r10,8), %ymm4

    # A[i][j][k-1..k+2] -> ymm5 (left neighbor)
    leaq (%rbx,%rax), %r11
    vmovupd -8(%r11,%r10,8), %ymm5

    # A[i][j][k+1..k+4] -> ymm6 (right neighbor)
    vmovupd 8(%r11,%r10,8), %ymm6

    # Sum the 6 neighbors
    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm5, %ymm6, %ymm8
    vaddpd %ymm7, %ymm8, %ymm7   # ymm7 = sum of neighbors

    # Multiply neighbors by 0.125
    vbroadcastsd .Lc_0125(%rip), %ymm9
    vmulpd %ymm9, %ymm7, %ymm7

    # Multiply A by 0.25
    vbroadcastsd .Lc_025(%rip), %ymm10
    vmulpd %ymm10, %ymm0, %ymm11

    # B = 0.25*A + 0.125*sum
    vaddpd %ymm7, %ymm11, %ymm7

    # Store to B
    leaq (%r12,%rax), %r11
    vmovupd %ymm7, (%r11,%r10,8)

    addq $4, %r10
    jmp .Lphase1_vec_loop

.Lphase1_vec_done:
    # Set k to start of scalar tail (n-4, since vector processed up to n-5)
    movq %r14, %r10
    subq $4, %r10            # k = n-4
    jmp .Lphase1_scalar_check

.Lphase1_scalar_only:
    movq $1, %r10            # start k at 1

.Lphase1_scalar_check:
    movq %r14, %rcx
    subq $2, %rcx            # rcx = n-2

.Lphase1_scalar_loop:
    cmpq %rcx, %r10
    jg .Lphase1_scalar_done

    # Compute scalar value
    leaq (%rbx,%rax), %r11
    movsd (%r11,%r10,8), %xmm0      # A[i][j][k]
    mulsd .Lc_025(%rip), %xmm0      # 0.25 * A

    # A[i+1][j][k]
    movq %r8, %rdx
    incq %rdx
    imulq %r14, %rdx
    addq %r9, %rdx
    imulq %r14, %rdx
    shlq $3, %rdx
    leaq (%rbx,%rdx), %rsi
    movsd (%rsi,%r10,8), %xmm1
    addsd %xmm1, %xmm0

    # A[i-1][j][k]
    movq %r8, %rdx
    decq %rdx
    imulq %r14, %rdx
    addq %r9, %rdx
    imulq %r14, %rdx
    shlq $3, %rdx
    leaq (%rbx,%rdx), %rsi
    movsd (%rsi,%r10,8), %xmm1
    addsd %xmm1, %xmm0

    # A[i][j+1][k]
    movq %r9, %rdx
    incq %rdx
    movq %r8, %r11
    imulq %r14, %r11
    addq %rdx, %r11
    imulq %r14, %r11
    shlq $3, %r11
    leaq (%rbx,%r11), %rsi
    movsd (%rsi,%r10,8), %xmm1
    addsd %xmm1, %xmm0

    # A[i][j-1][k]
    movq %r9, %rdx
    decq %rdx
    movq %r8, %r11
    imulq %r14, %r11
    addq %rdx, %r11
    imulq %r14, %r11
    shlq $3, %r11
    leaq (%rbx,%r11), %rsi
    movsd (%rsi,%r10,8), %xmm1
    addsd %xmm1, %xmm0

    # A[i][j][k+1]
    leaq (%rbx,%rax), %r11
    movsd 8(%r11,%r10,8), %xmm1
    addsd %xmm1, %xmm0

    # A[i][j][k-1]
    movsd -8(%r11,%r10,8), %xmm1
    addsd %xmm1, %xmm0

    # Multiply by 0.125
    mulsd .Lc_0125(%rip), %xmm0

    # Store to B
    leaq (%r12,%rax), %r11
    movsd %xmm0, (%r11,%r10,8)

    incq %r10
    jmp .Lphase1_scalar_loop

.Lphase1_scalar_done:
    incq %r9
    jmp .Lphase1_j_loop

.Lphase1_j_done:
    incq %r8
    jmp .Lphase1_i_loop

.Lphase1_done:

    # ================= Phase 2: A = f(B) =================
    # Same as Phase 1 but with A and B swapped
    movq $1, %r8             # i = 1

.Lphase2_i_loop:
    cmpq %rdi, %r8
    jg .Lphase2_done

    movq $1, %r9             # j = 1

.Lphase2_j_loop:
    cmpq %rdi, %r9
    jg .Lphase2_j_done

    # Compute base offset
    movq %r8, %rax
    imulq %r14, %rax
    addq %r9, %rax
    imulq %r14, %rax
    shlq $3, %rax

    # Check vectorization
    movq %r14, %rdx
    subq $6, %rdx
    js .Lphase2_scalar_only

    # Vectorized k loop
    movq $1, %r10
    movq %r14, %rcx
    subq $5, %rcx

.Lphase2_vec_loop:
    cmpq %rcx, %r10
    jg .Lphase2_vec_done

    # Base for B[i][j][k] (source is now B)
    leaq (%r12,%rax), %r11

    # B[i][j][k..k+3] -> ymm0
    vmovupd (%r11,%r10,8), %ymm0

    # B[i+1][j][k..k+3] -> ymm1
    movq %r8, %rdx
    incq %rdx
    imulq %r14, %rdx
    addq %r9, %rdx
    imulq %r14, %rdx
    shlq $3, %rdx
    leaq (%r12,%rdx), %rsi
    vmovupd (%rsi,%r10,8), %ymm1

    # B[i-1][j][k..k+3] -> ymm2
    movq %r8, %rdx
    decq %rdx
    imulq %r14, %rdx
    addq %r9, %rdx
    imulq %r14, %rdx
    shlq $3, %rdx
    leaq (%r12,%rdx), %rsi
    vmovupd (%rsi,%r10,8), %ymm2

    # B[i][j+1][k..k+3] -> ymm3
    movq %r9, %rdx
    incq %rdx
    movq %r8, %r11
    imulq %r14, %r11
    addq %rdx, %r11
    imulq %r14, %r11
    shlq $3, %r11
    leaq (%r12,%r11), %rsi
    vmovupd (%rsi,%r10,8), %ymm3

    # B[i][j-1][k..k+3] -> ymm4
    movq %r9, %rdx
    decq %rdx
    movq %r8, %r11
    imulq %r14, %r11
    addq %rdx, %r11
    imulq %r14, %r11
    shlq $3, %r11
    leaq (%r12,%r11), %rsi
    vmovupd (%rsi,%r10,8), %ymm4

    # B[i][j][k-1..k+2] -> ymm5
    leaq (%r12,%rax), %r11
    vmovupd -8(%r11,%r10,8), %ymm5

    # B[i][j][k+1..k+4] -> ymm6
    vmovupd 8(%r11,%r10,8), %ymm6

    # Sum neighbors
    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm5, %ymm6, %ymm8
    vaddpd %ymm7, %ymm8, %ymm7

    vbroadcastsd .Lc_0125(%rip), %ymm9
    vmulpd %ymm9, %ymm7, %ymm7

    vbroadcastsd .Lc_025(%rip), %ymm10
    vmulpd %ymm10, %ymm0, %ymm11

    vaddpd %ymm7, %ymm11, %ymm7

    # Store to A
    leaq (%rbx,%rax), %r11
    vmovupd %ymm7, (%r11,%r10,8)

    addq $4, %r10
    jmp .Lphase2_vec_loop

.Lphase2_vec_done:
    # Set k to start of scalar tail (n-4)
    movq %r14, %r10
    subq $4, %r10
    jmp .Lphase2_scalar_check

.Lphase2_scalar_only:
    movq $1, %r10

.Lphase2_scalar_check:
    movq %r14, %rcx
    subq $2, %rcx

.Lphase2_scalar_loop:
    cmpq %rcx, %r10
    jg .Lphase2_scalar_done

    # Source is B, dest is A
    leaq (%r12,%rax), %r11
    movsd (%r11,%r10,8), %xmm0
    mulsd .Lc_025(%rip), %xmm0

    # B[i+1][j][k]
    movq %r8, %rdx
    incq %rdx
    imulq %r14, %rdx
    addq %r9, %rdx
    imulq %r14, %rdx
    shlq $3, %rdx
    leaq (%r12,%rdx), %rsi
    movsd (%rsi,%r10,8), %xmm1
    addsd %xmm1, %xmm0

    # B[i-1][j][k]
    movq %r8, %rdx
    decq %rdx
    imulq %r14, %rdx
    addq %r9, %rdx
    imulq %r14, %rdx
    shlq $3, %rdx
    leaq (%r12,%rdx), %rsi
    movsd (%rsi,%r10,8), %xmm1
    addsd %xmm1, %xmm0

    # B[i][j+1][k]
    movq %r9, %rdx
    incq %rdx
    movq %r8, %r11
    imulq %r14, %r11
    addq %rdx, %r11
    imulq %r14, %r11
    shlq $3, %r11
    leaq (%r12,%r11), %rsi
    movsd (%rsi,%r10,8), %xmm1
    addsd %xmm1, %xmm0

    # B[i][j-1][k]
    movq %r9, %rdx
    decq %rdx
    movq %r8, %r11
    imulq %r14, %r11
    addq %rdx, %r11
    imulq %r14, %r11
    shlq $3, %r11
    leaq (%r12,%r11), %rsi
    movsd (%rsi,%r10,8), %xmm1
    addsd %xmm1, %xmm0

    # B[i][j][k+1]
    leaq (%r12,%rax), %r11
    movsd 8(%r11,%r10,8), %xmm1
    addsd %xmm1, %xmm0

    # B[i][j][k-1]
    movsd -8(%r11,%r10,8), %xmm1
    addsd %xmm1, %xmm0

    mulsd .Lc_0125(%rip), %xmm0

    # Store to A
    leaq (%rbx,%rax), %r11
    movsd %xmm0, (%r11,%r10,8)

    incq %r10
    jmp .Lphase2_scalar_loop

.Lphase2_scalar_done:
    incq %r9
    jmp .Lphase2_j_loop

.Lphase2_j_done:
    incq %r8
    jmp .Lphase2_i_loop

.Lphase2_done:

    # Decrement tsteps and loop
    decq %r15
    jmp .Ltloop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.align 8
.Lc_0125: .double 0.125
.Lc_025:  .double 0.25
