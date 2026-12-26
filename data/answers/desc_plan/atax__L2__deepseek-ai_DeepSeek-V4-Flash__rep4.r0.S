    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Save arguments to callee-saved registers
    movq %rdi, %r12        # m
    movq %rsi, %rbx        # n
    movq %rdx, %r13        # A
    movq %rcx, %r14        # x
    movq %r8, %r15         # y
    # %r9 = tmp (keep as is)

    # Compute tmp = A * x
    xorq %rax, %rax        # i = 0
.Ltmp_outer:
    cmpq %r12, %rax
    jge .Ltmp_done

    # tmp[i] = 0
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator vector = 0
    # Row base = A + i*n
    movq %r13, %rsi               # rowA = A
    movq %rax, %rcx               # i
    imulq %rbx, %rcx              # i*n
    leaq (%rsi,%rcx,8), %rsi      # rowA = A + i*n*8 bytes

    movq %r14, %rdi               # ptrX = x
    xorq %rdx, %rdx               # j = 0

    # Vectorized loop: while (j + 3 < n)
.Ltmp_vec:
    leaq 3(%rdx), %rcx
    cmpq %rbx, %rcx
    jge .Ltmp_tail

    vmovupd (%rsi), %ymm1         # load 4 doubles from A
    vmovupd (%rdi), %ymm2         # load 4 doubles from x
    vfmadd231pd %ymm2, %ymm1, %ymm0  # acc += A * x

    addq $32, %rsi                # advance A by 4 doubles
    addq $32, %rdi                # advance x by 4 doubles
    addq $4, %rdx                 # j += 4
    jmp .Ltmp_vec

.Ltmp_tail:
    # Horizontal add of %ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0    # xmm0 = low128 + high128
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm1    # xmm1 = sum of 4 lanes
    vmovsd %xmm1, (%r9,%rax,8)    # tmp[i] = partial sum

    # Scalar remainder loop
.Ltmp_scalar:
    cmpq %rbx, %rdx
    jge .Ltmp_next_row

    vmovsd (%rsi), %xmm2          # a_val
    vmovsd (%rdi), %xmm3          # x_val
    vmulsd %xmm3, %xmm2, %xmm2    # a*x
    vaddsd (%r9,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r9,%rax,8)    # tmp[i] += a*x

    addq $8, %rsi
    addq $8, %rdi
    incq %rdx
    jmp .Ltmp_scalar

.Ltmp_next_row:
    incq %rax
    jmp .Ltmp_outer

.Ltmp_done:
    # Zero out y[0..n-1]
    xorq %rax, %rax
.Lzero_vec:
    cmpq %rbx, %rax
    jge .Lzero_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%rax,8)
    addq $4, %rax
    jmp .Lzero_vec
.Lzero_done:
    # Handle remainder (if n % 4 != 0)
    movq %rbx, %rax
    andq $3, %rax                 # n % 4
    movq %rbx, %rcx
    subq %rax, %rcx               # n - (n%4)
.Lzero_tail:
    cmpq %rbx, %rcx
    jge .Lzero_tail_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%rcx,8)
    incq %rcx
    jmp .Lzero_tail
.Lzero_tail_done:

    # Compute y = A^T * tmp
    xorq %rax, %rax               # i = 0
.Ly_outer:
    cmpq %r12, %rax
    jge .Ly_done

    # Get t = tmp[i]
    vmovsd (%r9,%rax,8), %xmm0    # scalar t
    vbroadcastsd %xmm0, %ymm1     # ymm1 = {t,t,t,t}

    # Row base = A + i*n
    movq %r13, %rsi               # rowA = A
    movq %rax, %rcx               # i
    imulq %rbx, %rcx              # i*n
    leaq (%rsi,%rcx,8), %rsi      # rowA = A + i*n*8

    movq %r15, %rdi               # ptrY = y
    xorq %rdx, %rdx               # j = 0

    # Vectorized loop
.Ly_vec:
    leaq 3(%rdx), %rcx
    cmpq %rbx, %rcx
    jge .Ly_tail

    vmovupd (%rsi), %ymm2         # load 4 doubles from A row
    vmovupd (%rdi), %ymm3         # load current y values
    vfmadd231pd %ymm1, %ymm2, %ymm3  # y += A * t
    vmovupd %ymm3, (%rdi)         # store back

    addq $32, %rsi
    addq $32, %rdi
    addq $4, %rdx
    jmp .Ly_vec

.Ly_tail:
    # Scalar remainder
.Ly_scalar:
    cmpq %rbx, %rdx
    jge .Ly_next_row

    vmovsd (%rsi), %xmm2          # a_val
    vmulsd %xmm0, %xmm2, %xmm2    # a*t
    vaddsd (%rdi), %xmm2, %xmm2   # y[j] += a*t
    vmovsd %xmm2, (%rdi)          # store

    addq $8, %rsi
    addq $8, %rdi
    incq %rdx
    jmp .Ly_scalar

.Ly_next_row:
    incq %rax
    jmp .Ly_outer

.Ly_done:
    # Restore callee-saved registers
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size atax, .-atax
