/* x86-64 Linux, System V
 * void heat3d(long tsteps, long n, double *A, double *B)
 */

.text
.globl heat3d
.type heat3d, @function
.p2align 4

# Vector constants for 0.125 and 6.0
.align 32
.Lconst_0125:
    .double 0.125, 0.125, 0.125, 0.125
.Lconst_6.0:
    .double 6.0, 6.0, 6.0, 6.0
.Lconst_0125s:
    .double 0.125
.Lconst_6.0s:
    .double 6.0

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14      # r14 = tsteps
    movq %rsi, %r15      # r15 = n
    movq %rdx, %r12      # r12 = A
    movq %rcx, %r13      # r13 = B

    # Precompute strides
    # stride_j = n * 8
    movq %r15, %rbx
    shlq $3, %rbx        # rbx = n * 8

    # stride_i = n * n * 8 = rbx * n
    imulq %r15, %rbx     # rbx = n * n * 8

    # Check if we need to do any steps
    testq %r14, %r14
    jle .Ldone

.Ltstep_loop:
    # Step 1: B = f(A)
    movq %r12, %r8       # r8 = Src (A)
    movq %r13, %r9       # r9 = Dst (B)
    jmp .Ldo_step

    # Step 2: A = f(B)
.Lstep2_setup:
    movq %r13, %r8       # r8 = Src (B)
    movq %r12, %r9       # r9 = Dst (A)

.Ldo_step:
    # r8 = Src, r9 = Dst
    # rbx = stride_i, r15 = n
    # rax, rsi, rdi, rcx, rdx, r10, r11 are free

    # i loop: i from 1 to n-2
    movq $1, %rcx        # rcx = i
.Li_loop:
    # j loop: j from 1 to n-2
    movq $1, %rdx        # rdx = j

    # Calculate base offset for i, j = 1
    # offset = ((1*n + 1)*n + 1) * 8
    # Let's compute ((i*n + j)*n + 1) * 8 generally.
    # We will increment offsets by stride_j for j and stride_i for i.
    
    # Initial offset for i=1, j=1
    # (1*n + 1)*n + 1 = n^2 + n + 1
    # offset = (n^2 + n + 1) * 8
    movq %r15, %rax
    imulq %r15, %rax     # n^2
    addq %r15, %rax      # n^2 + n
    addq $1, %rax        # n^2 + n + 1
    shlq $3, %rax        # * 8

    leaq (%r8, %rax), %r11  # r11 = Src pointer to (1,1,1)
    leaq (%r9, %rax), %r10  # r10 = Dst pointer to (1,1,1)

.Lj_loop:
    # k loop: process n-3 elements
    # Vector part: 4 at a time
    # Scalar part: remainder
    
    # Number of elements in k interior: n - 3
    movq %r15, %rax
    subq $3, %rax        # rax = n - 3
    
    # Split into vec count and remainder
    movq %rax, %rsi      # rsi = temp count
    shrq $2, %rsi        # rsi = vec_count
    movq %rax, %rdi      # rdi = temp count
    andq $3, %rdi        # rdi = rem_count

    # Vector Loop
.Lvec_loop_check:
    testq %rsi, %rsi
    jle .Lscalar_start

.Lvec_loop:
    # Load C
    vmovupd (%r11), %ymm0

    # Load N (i+1)
    leaq (%r11, %rbx), %rax
    vmovupd (%rax), %ymm1

    # Load P (i-1)
    leaq -%rbx(%r11), %rax
    vmovupd (%rax), %ymm2

    # Load R (j+1)
    # stride_j is not in rbx. We need to compute it or store it.
    # We stored stride_i in rbx.
    # Let's recompute stride_j = n * 8 in a temporary register.
    movq %r15, %rax
    shlq $3, %rax        # rax = stride_j

    leaq (%r11, %rax), %rax
    vmovupd (%rax), %ymm3

    # Load L (j-1)
    leaq -%rax(%r11), %rax
    vmovupd (%rax), %ymm4

    # Load Up (k+1)
    leaq 8(%r11), %rax
    vmovupd (%rax), %ymm5

    # Load Down (k-1)
    leaq -8(%r11), %rax
    vmovupd (%rax), %ymm6

    # Sum = N + P + R + L + Up + Down
    vaddpd %ymm2, %ymm1, %ymm1  # ymm1 = N + P
    vaddpd %ymm3, %ymm1, %ymm1  # ymm1 += R
    vaddpd %ymm4, %ymm1, %ymm1  # ymm1 += L
    vaddpd %ymm5, %ymm1, %ymm1  # ymm1 += Up
    vaddpd %ymm6, %ymm1, %ymm1  # ymm1 += Down

    # Sum -= 6*C
    vmulpd .Lconst_6.0, %ymm0, %ymm7
    vsubpd %ymm7, %ymm1, %ymm1

    # Result = C + 0.125 * Sum
    vmulpd .Lconst_0125, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm1

    # Store
    vmovupd %ymm1, (%r10)

    # Increment pointers
    addq $32, %r11
    addq $32, %r10

    decq %rsi
    jne .Lvec_loop

.Lscalar_start:
    # Scalar Loop for remaining rdi elements
    testq %rdi, %rdi
    jle .Lk_done

.Lscalar_loop:
    # Load C
    movsd (%r11), %xmm0

    # Load N
    leaq (%r11, %rbx), %rax
    movsd (%rax), %xmm1

    # Load P
    leaq -%rbx(%r11), %rax
    movsd (%rax), %xmm2

    # stride_j
    movq %r15, %r11_tmp  # We need a temporary register. 
    # We are in scalar loop. rax is used for address calculation.
    # We can use r11? No, r11 is Src pointer.
    # We can use rdi? No, rdi is counter.
    # We can use rcx? No, rcx is i loop.
    # We can use rdx? No, rdx is j loop.
    # We can use r8, r9? They are Src/Dst base, but we are using r11, r10 which are pointers.
    # Wait, r8 and r9 are the base pointers for Src and Dst for the whole step.
    # r11 and r10 are the current pointers.
    # We can use r8 or r9 for temporary if we are careful? No, they are not used inside the k loop.
    # Let's use r8 as a temporary for stride_j calculation.
    # Actually, we can just recompute it.
    
    # Let's restart the scalar loop register usage properly.
    # We need a temporary for stride_j.
    # We can use r8.
    movq %r15, %r8
    shlq $3, %r8         # r8 = stride_j

    # Load R
    leaq (%r11, %r8), %rax
    movsd (%rax), %xmm3

    # Load L
    leaq -%r8(%r11), %rax
    movsd (%rax), %xmm4

    # Load Up
    leaq 8(%r11), %rax
    movsd (%rax), %xmm5

    # Load Down
    leaq -8(%r11), %rax
    movsd (%rax), %xmm6

    # Sum
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    # Sum -= 6*C
    mulsd .Lconst_6.0s(%rip), %xmm0, %xmm7
    subsd %xmm7, %xmm1

    # Result
    mulsd .Lconst_0125s(%rip), %xmm1, %xmm1
    addsd %xmm0, %xmm1

    movsd %xmm1, (%r10)

    addq $8, %r11
    addq $8, %r10

    decq %rdi
    jne .Lscalar_loop

.Lk_done:
    # Next j
    addq $1, %rdx
    movq %r15, %rax
    subq $2, %rax       # n-2
    cmpq %rax, %rdx
    jle .Lj_loop

    # Next i
    addq $1, %rcx
    cmpq %rax, %rcx      # rax is still n-2
    jle .Li_loop

    # End of do_step
    decq %r14
    jne .Ltstep_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size heat3d, .-heat3d
