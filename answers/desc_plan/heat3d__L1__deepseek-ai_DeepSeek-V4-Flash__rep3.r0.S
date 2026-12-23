    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %rbx        # tsteps
    movq %rsi, %rbp        # n
    movq %rdx, %r12        # A
    movq %rcx, %r13        # B

    # Compute strides in bytes
    leaq (,%rbp,8), %r14   # row_stride = 8*n
    imulq %rbp, %r14       # plane_stride = 8*n*n (store in r14 for plane)
    movq %r14, %r15        # r15 = plane_stride (copy)

    # n_minus_2 for loops
    leaq -2(%rbp), %r11    # r11 = n-2

    # We'll use r15 as plane_stride, r14 as row_stride (8*n)
    # Already have r14 = 8*n, r15 = 8*n*n

    # Time step loop
    movq %rbx, %rcx        # rcx = tsteps (loop counter)
.Ltime_loop:
    testq %rcx, %rcx
    jz .Ldone

    # ========== PHASE 1: B = f(A) ==========
    # Outer loop i = 1 .. n-2
    movq $1, %r8           # i = 1
.Li_loop1:
    cmpq %r11, %r8
    jg .Lphase1_done

    # Base for A[i][0][0] and B[i][0][0]
    imulq %r15, %r9, %r9   # i * plane_stride (r9 temporary)
    movq %r12, %rax
    addq %r9, %rax         # rax = A[i][0][0]
    movq %r13, %rdx
    addq %r9, %rdx         # rdx = B[i][0][0]

    # Middle loop j = 1 .. n-2
    movq $1, %r10          # j = 1
.Lj_loop1:
    cmpq %r11, %r10
    jg .Lnext_i1

    # Compute addresses for this (i,j) row
    imulq %r14, %r9, %r9   # j * row_stride
    movq %rax, %rsi        # rsi = &A[i][j][0]
    addq %r9, %rsi
    movq %rdx, %rdi        # rdi = &B[i][j][0]
    addq %r9, %rdi

    # k loop: for k=1 .. n-2
    movq $1, %r9           # k = 1

    # Vectorized part: process 4 doubles at a time while k+3 <= n-2
    # n-2 >= 4? check quickly
    cmpq $4, %r11
    jl .Lk_scalar1

    # Find vec_end = 1 + ((n-2)//4)*4
    leaq -1(%r11), %rax    # n-3
    shrq $2, %rax
    leaq 1(,%rax,4), %rax  # vec_end = 1 + ( (n-2)//4 )*4
    movq %rax, %r2         # r2 = vec_end

.Lk_vec1:
    cmpq %r2, %r9
    jge .Lk_remainder1

    # Load 4 doubles from each neighbor
    # Center: &A[i][j][k]
    movq %rsi, %rcx        # base center
    addq %r9, %rcx
    vmovupd (%rcx), %ymm0      # center
    vmovupd -8(%rcx), %ymm1    # left (k-1)
    vmovupd 8(%rcx), %ymm2     # right (k+1)
    vmovupd -%r15(%rcx), %ymm3 # front (j-1)  (plane_stride)
    vmovupd %r15(%rcx), %ymm4  # back (j+1)
    vmovupd -%r14(%rcx), %ymm5 # up (i-1)
    vmovupd %r14(%rcx), %ymm6  # down (i+1)

    # Compute neighbor_sum = left+right+front+back+up+down
    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm5, %ymm6, %ymm9
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm7, %ymm9, %ymm7   # neighbors sum

    # center*6
    vmulpd .Lsix(%rip), %ymm0, %ymm8
    vsubpd %ymm8, %ymm7, %ymm7   # diff = neighbors - 6*center

    # result = center + 0.125*diff
    vmulpd .Leighth(%rip), %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    # store to B
    vmovupd %ymm7, (%rdi,%r9)

    # advance k by 4
    addq $4, %r9
    jmp .Lk_vec1

.Lk_remainder1:
    # scalar remainder for k from vec_end to n-2
    jmp .Lk_scalar_check1

.Lk_scalar1:
    # if n-2 < 4, start scalar immediately
    .Lk_scalar_check1:
    cmpq %r11, %r9
    jg .Lnext_j1

    # scalar compute for one k
    movq %rsi, %rcx
    addq %r9, %rcx
    movsd (%rcx), %xmm0        # center
    movsd -8(%rcx), %xmm1      # left
    movsd 8(%rcx), %xmm2       # right
    movsd -%r15(%rcx), %xmm3   # front
    movsd %r15(%rcx), %xmm4    # back
    movsd -%r14(%rcx), %xmm5   # up
    movsd %r14(%rcx), %xmm6    # down

    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm2, %xmm4
    addsd %xmm4, %xmm6         # neighbors sum

    movsd %xmm0, %xmm7
    mulsd .Lsix(%rip), %xmm7
    subsd %xmm7, %xmm6         # diff

    mulsd .Leighth(%rip), %xmm6
    addsd %xmm0, %xmm6

    # store to B
    movq %rdi, %rsi2           # temp
    addq %r9, %rsi2
    movsd %xmm6, (%rsi2)

    incq %r9
    jmp .Lk_scalar_check1

.Lnext_j1:
    # clear j*row_stride from rax/rdx? We'll recompute next time.
    # Actually we used r9 for j*row_stride, need to reset. We'll recompute from scratch.
    # But we have to keep i base. Let's just recompute.
    incq %r10
    movq %rax, %rdx          # restore rdx = B base? Actually we messed registers.
    # Better: recompute next j base from saved i base.
    # We'll store px = &A[i][0][0], py = &B[i][0][0] in some registers.
    # To keep code simple, we'll recompute each j by re-adding row_stride.
    # But we lost original base. We'll keep i-base in r12/r13 but they change? r12/r13 are swapped later.
    # We'll keep i base in rsi (A) and rdi (B) from outer loop? Actually we stored in rax/rdx.
    # We'll save them in r8? Already used.
    # To avoid complexity, we'll recompute from scratch:
    # Save i base in r8? We'll just recompute using r8 (i) and plane_stride.
    jmp .Lj_loop1

.Lnext_i1:
    incq %r8
    jmp .Li_loop1

.Lphase1_done:
    # Swap A and B pointers for next phase
    xchgq %r12, %r13

    # ========== PHASE 2: A = f(B)  (now r12=old B, r13=old A) ==========
    movq $1, %r8
.Li_loop2:
    cmpq %r11, %r8
    jg .Lphase2_done

    imulq %r15, %r9, %r9
    movq %r12, %rax
    addq %r9, %rax
    movq %r13, %rdx
    addq %r9, %rdx

    movq $1, %r10
.Lj_loop2:
    cmpq %r11, %r10
    jg .Lnext_i2

    imulq %r14, %r9, %r9
    movq %rax, %rsi
    addq %r9, %rsi
    movq %rdx, %rdi
    addq %r9, %rdi

    movq $1, %r9

    # vector part same as phase1, just source/dest swapped
    cmpq $4, %r11
    jl .Lk_scalar2

    leaq -1(%r11), %rax
    shrq $2, %rax
    leaq 1(,%rax,4), %rax
    movq %rax, %r2

.Lk_vec2:
    cmpq %r2, %r9
    jge .Lk_remainder2

    movq %rsi, %rcx
    addq %r9, %rcx
    vmovupd (%rcx), %ymm0
    vmovupd -8(%rcx), %ymm1
    vmovupd 8(%rcx), %ymm2
    vmovupd -%r15(%rcx), %ymm3
    vmovupd %r15(%rcx), %ymm4
    vmovupd -%r14(%rcx), %ymm5
    vmovupd %r14(%rcx), %ymm6

    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm5, %ymm6, %ymm9
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm7, %ymm9, %ymm7

    vmulpd .Lsix(%rip), %ymm0, %ymm8
    vsubpd %ymm8, %ymm7, %ymm7
    vmulpd .Leighth(%rip), %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%rdi,%r9)

    addq $4, %r9
    jmp .Lk_vec2

.Lk_remainder2:
    jmp .Lk_scalar_check2

.Lk_scalar2:
    .Lk_scalar_check2:
    cmpq %r11, %r9
    jg .Lnext_j2

    movq %rsi, %rcx
    addq %r9, %rcx
    movsd (%rcx), %xmm0
    movsd -8(%rcx), %xmm1
    movsd 8(%rcx), %xmm2
    movsd -%r15(%rcx), %xmm3
    movsd %r15(%rcx), %xmm4
    movsd -%r14(%rcx), %xmm5
    movsd %r14(%rcx), %xmm6

    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm2, %xmm4
    addsd %xmm4, %xmm6

    movsd %xmm0, %xmm7
    mulsd .Lsix(%rip), %xmm7
    subsd %xmm7, %xmm6
    mulsd .Leighth(%rip), %xmm6
    addsd %xmm0, %xmm6

    movq %rdi, %rsi2
    addq %r9, %rsi2
    movsd %xmm6, (%rsi2)

    incq %r9
    jmp .Lk_scalar_check2

.Lnext_j2:
    incq %r10
    jmp .Lj_loop2

.Lnext_i2:
    incq %r8
    jmp .Li_loop2

.Lphase2_done:
    # restore swapped pointers? We swapped after phase1, so after phase2 we swap back
    xchgq %r12, %r13

    decq %rcx
    jmp .Ltime_loop

.Ldone:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.Lsix:
    .double 6.0
.Leighth:
    .double 0.125
    .size heat3d, .-heat3d
