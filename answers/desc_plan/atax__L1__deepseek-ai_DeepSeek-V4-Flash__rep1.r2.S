.globl atax
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

atax:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r13          # r13 = m
    movq %rsi, %r12          # r12 = n
    movq %rdx, %r14          # r14 = A (base)
    movq %rcx, %r15          # r15 = x
    movq %r8, %rbx           # rbx = y (we'll use rbx for y pointer)
    movq %r9, %r10           # r10 = tmp (we'll use r10 for tmp pointer)

    # ---------- Step 0: zero y[0..n-1] ----------
    vxorps %ymm0, %ymm0, %ymm0
    movq %r12, %rax          # rax = n
    movq %rbx, %r11          # r11 = y pointer for zeroing
    xorl %ecx, %ecx          # ecx = 0 as index

zero_loop:
    cmpq %rax, %rcx
    jge zero_done
    leaq (%rbx,%rcx,8), %r11
    # full 4-element vector?
    movq %rax, %rdx
    subq %rcx, %rdx
    cmpq $4, %rdx
    jl zero_scalar
    vmovupd %ymm0, (%r11)
    addq $4, %rcx
    jmp zero_loop

zero_scalar:
    # zero remaining 1-3 elements
    movq %rax, %rdx
    subq %rcx, %rdx
    cmpq $0, %rdx
    jle zero_done
zero_scalar_loop:
    vmovsd %xmm0, (%r11)
    addq $1, %rcx
    addq $8, %r11
    movq %rax, %rdx
    subq %rcx, %rdx
    cmpq $0, %rdx
    jg zero_scalar_loop
zero_done:

    # ---------- Outer loop over rows i = 0..m-1 ----------
    xorl %ebx, %ebx          # rbx = i = 0
outer_loop:
    cmpq %r13, %rbx
    jge done

    # row_ptr = A + i*n*8
    movq %rbx, %rax
    imulq %r12, %rax         # rax = i*n
    shlq $3, %rax            # rax = i*n*8
    addq %r14, %rax          # rax = row_ptr

    # ---- Part A: compute tmp[i] = sum A[i][j]*x[j] ----
    vxorps %ymm0, %ymm0, %ymm0   # sum = 0
    movq %r12, %rcx          # rcx = n (column count)
    xorl %r11d, %r11d        # j = 0 (index for columns)

    # vectors
sum_vec_loop:
    cmpq $4, %rcx
    jl sum_scalar
    vmovupd (%rax,%r11,8), %ymm2       # load 4 A elements
    vmovupd (%r15,%r11,8), %ymm3       # load 4 x elements
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $4, %r11
    subq $4, %rcx
    jmp sum_vec_loop

sum_scalar:
    testq %rcx, %rcx
    jle sum_done
sum_scalar_loop:
    vmovsd (%rax,%r11,8), %xmm2
    vmovsd (%r15,%r11,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %r11
    decq %rcx
    jnz sum_scalar_loop

sum_done:
    # horizontal reduce ymm0 -> scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    # store tmp[i]
    movq %r10, %rdx
    movq %rbx, %rax
    shlq $3, %rax
    addq %rax, %rdx
    vmovsd %xmm0, (%rdx)

    # ---- Part B: y[j] += A[i][j] * tmp[i] ----
    # broadcast tmp[i] to all lanes
    vbroadcastsd (%rdx), %ymm1

    # reset column index
    movq %r12, %rcx
    xorl %r11d, %r11d

col_vec_loop:
    cmpq $4, %rcx
    jl col_scalar
    vmovupd (%rax,%r11,8), %ymm2       # load 4 A
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%rbx,%r11,8), %ymm3       # load 4 y
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%r11,8)       # store back
    addq $4, %r11
    subq $4, %rcx
    jmp col_vec_loop

col_scalar:
    testq %rcx, %rcx
    jle col_done
col_scalar_loop:
    vmovsd (%rax,%r11,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%rbx,%r11,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx,%r11,8)
    incq %r11
    decq %rcx
    jnz col_scalar_loop
col_done:

    # next row
    incq %rbx
    jmp outer_loop

done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
