.globl mvt
.type mvt, @function
mvt:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    movq %rdi, %rbx            # n
    movq %rsi, %r12            # x1
    movq %rdx, %r13            # x2
    movq %rcx, %r14            # y_1
    movq %r8, %r15             # y_2
    movq %r9, %rbp             # A

    # ------------- Row loop for x1 -------------
    xorl %ecx, %ecx            # i = 0
.Lrow_outer:
    cmpq %rbx, %rcx
    jge .Lrow_done

    # r8 = pointer to A[i][0] = A + i*n*8
    movq %rcx, %r8
    imulq %rbx, %r8
    imulq $8, %r8, %r8
    addq %rbp, %r8

    vxorpd %ymm0, %ymm0, %ymm0 # vector accumulator (4 doubles)
    
    # inner loop j = 0
    xorl %r9d, %r9d
.Lrow_inner:
    # check if remaining >= 4
    movq %rbx, %r10
    subq %r9, %r10
    cmpq $4, %r10
    jl .Lrow_tail

    # vector: load 4 A elements, 4 y_1, multiply and add
    vmovupd (%r8,%r9,8), %ymm2
    vmovupd (%r14,%r9,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $4, %r9
    jmp .Lrow_inner

.Lrow_tail:
    # scalar tail - process remaining 0-3 elements
    cmpq %rbx, %r9
    jge .Lrow_reduce
    
    # load scalar A[i][j] and y_1[j]
    movsd (%r8,%r9,8), %xmm2
    movsd (%r14,%r9,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    # accumulate scalar into xmm1 (we'll use xmm1 temporarily)
    vaddsd %xmm2, %xmm1, %xmm1
    incq %r9
    jmp .Lrow_tail

.Lrow_reduce:
    # add scalar tail sum to vector accumulator
    # first, extract scalar from xmm1 and add to one lane
    # better: just add xmm1 to lane 0 of ymm0
    vaddsd %xmm1, %xmm0, %xmm0
    
    # now horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0  # xmm0 = [a0+a2, a1+a3, a2+?, a3+?]
    vhaddpd %xmm0, %xmm0, %xmm0 # xmm0 = [sum, sum, sum, sum]
    # now xmm0[0] contains the total sum

    # add to x1[i]
    movsd (%r12,%rcx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    movsd %xmm1, (%r12,%rcx,8)

    incq %rcx
    jmp .Lrow_outer
.Lrow_done:

    # ------------- Column loop for x2 -------------
    xorl %ecx, %ecx            # i = 0 (column index)
.Lcol_outer:
    cmpq %rbx, %rcx
    jge .Lcol_done

    vxorpd %ymm0, %ymm0, %ymm0 # vector accumulator
    vxorpd %xmm1, %xmm1, %xmm1 # scalar accumulator for tail
    
    # r8 = pointer to A[0][i] = A + i*8
    movq %rcx, %r8
    imulq $8, %r8, %r8
    addq %rbp, %r8

    # inner loop j = 0
    xorl %r9d, %r9d
.Lcol_inner:
    # check if remaining >= 4
    movq %rbx, %r10
    subq %r9, %r10
    cmpq $4, %r10
    jl .Lcol_tail

    # load 4 A[j][i] = A + (j*n + i)*8 for j = r9, r9+1, r9+2, r9+3
    # We need to compute addresses for each j since they're strided
    # Process them one at a time but accumulate into vector
    
    # j = r9
    movq %r9, %r11
    imulq %rbx, %r11          # j*n
    shlq $3, %r11             # j*n*8
    movq (%r8,%r11), %xmm2    # load scalar A[j][i]
    movsd (%r15,%r9,8), %xmm3 # load scalar y_2[j]
    vmulsd %xmm3, %xmm2, %xmm2
    # put into lane 0 of ymm2
    vmovq %xmm2, %xmm4
    vinsertf128 $0, %xmm4, %ymm4, %ymm4
    
    # j = r9+1
    leaq 1(%r9), %r11
    imulq %rbx, %r11
    shlq $3, %r11
    movq (%r8,%r11), %xmm2
    movsd (%r15,%r11,1), %xmm3  # y_2[r9+1]
    vmulsd %xmm3, %xmm2, %xmm2
    vmovq %xmm2, %xmm5
    vinsertf128 $0, %xmm5, %ymm5, %ymm5
    
    # j = r9+2
    leaq 2(%r9), %r11
    imulq %rbx, %r11
    shlq $3, %r11
    movq (%r8,%r11), %xmm2
    movsd (%r15,%r11,1), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vmovq %xmm2, %xmm6
    vinsertf128 $0, %xmm6, %ymm6, %ymm6
    
    # j = r9+3
    leaq 3(%r9), %r11
    imulq %rbx, %r11
    shlq $3, %r11
    movq (%r8,%r11), %xmm2
    movsd (%r15,%r11,1), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vmovq %xmm2, %xmm7
    vinsertf128 $0, %xmm7, %ymm7, %ymm7
    
    # combine lanes 0-3 into ymm2
    vpinsrq $1, %xmm5, %xmm4, %xmm4
    vpinsrq $1, %xmm7, %xmm6, %xmm6
    vinsertf128 $1, %xmm6, %ymm4, %ymm2
    
    vaddpd %ymm2, %ymm0, %ymm0
    
    addq $4, %r9
    jmp .Lcol_inner

.Lcol_tail:
    cmpq %rbx, %r9
    jge .Lcol_reduce
    # scalar: A[j][i] = A + (j*n + i)*8
    movq %r9, %r11
    imulq %rbx, %r11          # j*n
    shlq $3, %r11             # j*n*8
    movsd (%r8,%r11), %xmm2   # load scalar A[j][i]
    movsd (%r15,%r9,8), %xmm3 # load scalar y_2[j]
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %r9
    jmp .Lcol_tail

.Lcol_reduce:
    # add scalar tail to vector accumulator
    vaddsd %xmm1, %xmm0, %xmm0
    
    # horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
    # add to x2[i]
    movsd (%r13,%rcx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    movsd %xmm1, (%r13,%rcx,8)

    incq %rcx
    jmp .Lcol_outer
.Lcol_done:

    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size mvt, .-mvt
