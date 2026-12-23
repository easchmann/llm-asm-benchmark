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
    movq %rax, %r11_tmp  # We need r11 for pointer? No, r11 is Src pointer.
                         # We used r11 as pointer. Need a temp register for count.
                         # r11 is Src pointer. r10 is Dst pointer.
                         # We can use r12? No, r12 is A. r13 is B.
                         # We can use rax for count, and preserve it or recompute.
                         # Let's use r11 for vector count? No, r11 is pointer.
                         # Let's use a different register for counts.
                         # rax = n-3.
                         # vec_count = (n-3) / 4
                         # rem = (n-3) % 4
                         
                         # We have r8, r9, rbx (stride_i), r15 (n), rcx (i), rdx (j).
                         # Free: rax, rsi, rdi, r10 (dst ptr), r11 (src ptr).
                         # Wait, r10 and r11 are pointers.
                         # We can use rsi and rdi for counts.
                         
                         movq %rax, %rsi
                         shrq $2, %rsi    # rsi = vec_count
                         andq $3, %rax    # rax = rem_count

                         # Vector Loop
.Lvec_loop_check:
                         testq %rsi, %rsi
                         jle .Lscalar_start

.Lvec_loop:
                         # Load C
                         vmovupd (%r11), %ymm0

                         # Load N (i+1)
                         leaq (%r11, %rbx), %rsi
                         vmovupd (%rsi), %ymm1

                         # Load P (i-1)
                         leaq -%rbx(%r11), %rsi
                         vmovupd (%rsi), %ymm2

                         # Load R (j+1)
                         leaq (%r11, %rbx), %rsi  # Wrong! stride_j is not rbx.
                         # stride_j = n*8. We lost it?
                         # We have rbx = stride_i = n*n*8.
                         # stride_j = n*8. We can compute it or store it.
                         # Let's store stride_j in r14? No, r14 is tsteps (but we are in step, so tsteps count is decremented later).
                         # Actually, r14 is tsteps. We can use r14 for stride_j? No, we need tsteps for outer loop.
                         # But we are inside the tsteps loop body. We can use r14 temporarily if we are careful?
                         # No, better to use a callee saved reg or recompute.
                         # Let's save stride_j in r12? No, r12 is A.
                         # Let's use r11? No, r11 is Src pointer.
                         # Let's use r10? No, r10 is Dst pointer.
                         # We have rsi, rdi available for addresses.
                         # We can recompute stride_j from n (r15).
                         movq %r15, %rax
                         shlq $3, %rax    # rax = stride_j

                         # Reload R (j+1)
                         leaq (%r11, %rax), %rsi
                         vmovupd (%rsi), %ymm3

                         # Load L (j-1)
                         leaq -%rax(%r11), %rsi
                         vmovupd (%rsi), %ymm4

                         # Load Up (k+1)
                         leaq 8(%r11), %rsi
                         vmovupd (%rsi), %ymm5

                         # Load Down (k-1)
                         leaq -8(%r11), %rsi
                         vmovupd (%rsi), %ymm6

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
                         # Scalar Loop for remaining rax elements
                         testq %rax, %rax
                         jle .Lk_done

.Lscalar_loop:
                         # Load C
                         movsd (%r11), %xmm0

                         # Load N
                         leaq (%r11, %rbx), %rsi
                         movsd (%rsi), %xmm1

                         # Load P
                         leaq -%rbx(%r11), %rsi
                         movsd (%rsi), %xmm2

                         # stride_j
                         movq %r15, %rax
                         shlq $3, %rax

                         # Load R
                         leaq (%r11, %rax), %rsi
                         movsd (%rsi), %xmm3

                         # Load L
                         leaq -%rax(%r11), %rsi
                         movsd (%rsi), %xmm4

                         # Load Up
                         leaq 8(%r11), %rsi
                         movsd (%rsi), %xmm5

                         # Load Down
                         leaq -8(%r11), %rsi
                         movsd (%rsi), %xmm6

                         # Sum
                         addsd %xmm2, %xmm1
                         addsd %xmm3, %xmm1
                         addsd %xmm4, %xmm1
                         addsd %xmm5, %xmm1
                         addsd %xmm6, %xmm1

                         # Sum -= 6*C
                         mulsd .Lconst_6.0s, %xmm0, %xmm7
                         subsd %xmm7, %xmm1

                         # Result
                         mulsd .Lconst_0125s, %xmm1, %xmm1
                         addsd %xmm0, %xmm1

                         movsd %xmm1, (%r10)

                         addq $8, %r11
                         addq $8, %r10

                         decq %rax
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
                         movq %r15, %r14_tmp  # Dummy to avoid using r14 incorrectly? No, we don't use r14 here.
                         # Return to caller of inline step? No, it's fallthrough.
                         # We need to go back to the main tsteps loop.
                         # The structure is:
                         # Ltstep:
                         #   setup step 1
                         #   jmp do_step
                         # step2_setup:
                         #   setup step 2
                         # do_step:
                         #   ...
                         #   dec tsteps
                         #   jne Ltstep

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
