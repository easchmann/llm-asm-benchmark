.globl gesummv
.text

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments (System V):
    # rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    movq %rdi, %r12          # n
    movq %rsi, %r13          # A
    movq %rdx, %r14          # B
    movq %rcx, %r15          # tmp (save for later use)

    # Prepare broadcasted alpha and beta in ymm registers for the second loop
    vbroadcastsd %xmm0, %ymm6   # ymm6 = [alpha alpha alpha alpha]
    vbroadcastsd %xmm1, %ymm7   # ymm7 = [beta  beta  beta  beta ]

    # Also keep scalar alpha/beta in xmm8/xmm9 for scalar remainder
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Outer loop over rows: i = 0 .. n-1
    xorq %rbx, %rbx          # i = 0
.Lrow_loop:
    cmpq %r12, %rbx
    jge .Ldone

    # Compute row base pointers
    # A_row = A + i*n
    movq %r13, %rax          # A base
    imulq %r12, %rbx         # i*n
    leaq (%rax,%rbx,8), %r10 # r10 = A_row (byte offset already scaled by 8, but imulq gave i*n, need *8)
    # Fix: we multiplied rbx by n, but we need *8 bytes per element
    movq %rbx, %rbp          # save i*n for later
    imulq $8, %rbp           # byte offset = i*n*8
    movq %r13, %r10
    addq %rbp, %r10          # r10 = A_row

    # B_row = B + i*n*8
    movq %r14, %r11
    addq %rbp, %r11          # r11 = B_row

    # tmp[i] scalar address computation
    movq %r15, %rdi          # tmp base
    leaq (%rdi,%rbx,8), %rdi # tmp + i*8 (note: rbx was i*n, so need to fix)
    # Actually we need i*8, not i*n*8. Let's fix:
    # rbx currently holds i*n, so we need to recompute i*8
    # Better: save original i in another register
    # Let's do this differently: use rbp for i*8
    movq %rbx, %rbp          # save i*n
    movq %rbx, %rax
    xorq %rdx, %rdx
    divq %r12                # rax = i (quotient), rdx = 0 (rem)
    imulq $8, %rax, %rax     # i*8
    leaq (%r15,%rax), %rdi   # tmp[i] address

    # First inner loop: compute tmp[i] = sum(A[i][j]*x[j])
    xorq %rcx, %rcx          # j = 0
    vxorpd %ymm0, %ymm0, %ymm0   # acc = 0
    # Determine vectorizable length: limit = n - (n % 4)
    movq %r12, %rax
    andq $~3, %rax           # rax = n rounded down to multiple of 4
    cmpq %rax, %rcx
    jge .Lscalar_tmp

.Lvector_tmp:
    # Load 4 doubles from A_row + j*8
    vmovupd (%r10,%rcx,8), %ymm1
    # Load 4 doubles from x + j*8
    vmovupd (%r8,%rcx,8), %ymm2
    # acc += A_vec * x_vec
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvector_tmp

    # Horizontal reduction of ymm0 -> scalar double
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovapd %xmm0, %xmm10    # sum in xmm10

.Lscalar_tmp:
    # Scalar remainder for tmp
    cmpq %r12, %rcx
    jge .Lstore_tmp
.Lscalar_tmp_loop:
    vmovsd (%r10,%rcx,8), %xmm11   # A[i][j]
    vmovsd (%r8,%rcx,8), %xmm12    # x[j]
    vmulsd %xmm12, %xmm11, %xmm11  # A*x
    vaddsd %xmm11, %xmm10, %xmm10  # sum += A*x
    incq %rcx
    cmpq %r12, %rcx
    jl .Lscalar_tmp_loop

.Lstore_tmp:
    vmovsd %xmm10, (%rdi)    # tmp[i] = scalar sum

    # ---- Second inner loop: y[i] = alpha*tmp[i] + beta * sum(B[i][j]*x[j])
    # Recompute row pointers (B_row already in r11)
    xorq %rcx, %rcx          # j = 0
    vxorpd %ymm0, %ymm0, %ymm0   # acc_B = 0
    cmpq %rax, %rcx
    jge .Lscalar_B

.Lvector_B:
    vmovupd (%r11,%rcx,8), %ymm1   # B row
    vmovupd (%r8,%rcx,8), %ymm2    # x
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq $4, %rcx
    cmpq %rax, %rcx
    jl .Lvector_B

    # Horizontal reduce acc_B
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovapd %xmm0, %xmm10    # scalar_B in xmm10

.Lscalar_B:
    cmpq %r12, %rcx
    jge .Lcompute_y
.Lscalar_B_loop:
    vmovsd (%r11,%rcx,8), %xmm11   # B[i][j]
    vmovsd (%r8,%rcx,8), %xmm12    # x[j]
    vmulsd %xmm12, %xmm11, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    incq %rcx
    cmpq %r12, %rcx
    jl .Lscalar_B_loop

.Lcompute_y:
    # y[i] = alpha * tmp[i] + beta * scalar_B
    vmovsd (%rdi), %xmm11    # tmp[i]
    vmulsd %xmm8, %xmm11, %xmm11   # alpha * tmp[i]
    vmulsd %xmm9, %xmm10, %xmm10   # beta * scalar_B
    vaddsd %xmm10, %xmm11, %xmm11  # sum
    # Store to y[i]
    movq %r9, %rax
    movq %rbx, %rbp          # careful: rbx = i*n, need i*8
    movq %rbx, %rdx
    xorq %rsi, %rsi
    divq %r12                # rdx:rax = i (quotient), rest 0
    imulq $8, %rax, %rax
    leaq (%r9,%rax), %rax
    vmovsd %xmm11, (%rax)

    # Increment row index (restore original i)
    movq %rbx, %rax
    xorq %rdx, %rdx
    divq %r12                # rax = i
    incq %rax                # i++
    imulq %r12, %rax, %rax   # (i+1)*n
    movq %rax, %rbx          # rbx = (i+1)*n
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
