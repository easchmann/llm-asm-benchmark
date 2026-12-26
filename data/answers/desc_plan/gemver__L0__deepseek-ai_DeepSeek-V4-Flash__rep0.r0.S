    .text
    .globl gemver

gemver:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp             # align stack to 16

    # Save arguments
    movq %rdi, %rbx           # n
    movq %rcx, %r12           # A
    movq %r8, %r15            # u1
    movq %r9, %r8             # v1
    movq 8(%rsp), %r9         # u2 (after sub, offsets shift by 8)
    movq 16(%rsp), %r10       # v2
    movq 24(%rsp), %r11       # w
    movq 32(%rsp), %r13       # x
    movq 40(%rsp), %r14       # y
    movq 48(%rsp), %rsi       # z (using rsi as scratch base)

    # Save alpha and beta
    vmovapd %xmm0, %xmm13     # alpha
    vmovapd %xmm1, %xmm14     # beta

    # Compute n*8 = byte stride for rows
    leaq (%rbx,%rbx,8), %rax  # rax = 9*n
    leaq (%rax,%rax,8), %rax  # rax = 81*n
    shlq $3, %rbx             # rbx = n*8 (byte stride for row)
    movq %rbx, %rdx           # rdx = n*8 (keep for later)
    shrq $3, %rbx             # restore n in rbx (since we shifted, but we need original n later; store original in another reg)
    # Actually, we messed up. Let's redo clean.

    # Reload n from the saved register correctly
    movq %rdi, %rbx           # n
    movq %rdi, %rax           # we'll compute row stride separately
    shlq $3, %rax             # rax = n*8 (row byte stride)
    movq %rax, %rdx           # save row stride in rdx

    # -------------------------------------------------------------
    # Loop 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # i in rcx (outer), j in rdi (inner)
    xorq %rcx, %rcx           # i = 0
L1_outer:
    cmpq %rbx, %rcx
    jge L1_done

    # Load u1[i] and u2[i]
    movq (%r15,%rcx,8), %xmm10   # u1[i]
    movq (%r9,%rcx,8), %xmm11    # u2[i]
    vbroadcastsd %xmm10, %ymm8
    vbroadcastsd %xmm11, %ymm9

    # Row base = A + i*n (byte offset = i*row_stride)
    movq %r12, %rax
    imulq %rcx, %rdx            # rdx = i*row_stride
    addq %rdx, %rax             # rax = row base

    xorq %rdi, %rdi             # j = 0
L1_inner:
    cmpq %rbx, %rdi
    jge L1_next_i
    # Vector part: process 4 doubles
    leaq (%rax,%rdi,8), %rsi
    vmovapd (%r8,%rdi,8), %ymm0     # v1[j..j+3]
    vmovapd (%r10,%rdi,8), %ymm1     # v2[j..j+3]
    vmulpd %ymm8, %ymm0, %ymm0       # u1[i]*v1[j]
    vmulpd %ymm9, %ymm1, %ymm1       # u2[i]*v2[j]
    vaddpd %ymm0, %ymm1, %ymm0
    vmovapd (%rsi), %ymm2            # A[i*n+j..]
    vaddpd %ymm0, %ymm2, %ymm2
    vmovapd %ymm2, (%rsi)
    addq $4, %rdi
    cmpq %rbx, %rdi
    jl L1_inner
    # Scalar tail
    movq %rdi, %rsi
    jmp L1_tail_check
L1_tail_check:
    cmpq %rbx, %rsi
    jge L1_next_i
    movq (%rax,%rsi,8), %xmm2
    movq (%r8,%rsi,8), %xmm0
    movq (%r10,%rsi,8), %xmm1
    mulsd %xmm10, %xmm0
    mulsd %xmm11, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm2, %xmm1
    movq %xmm1, (%rax,%rsi,8)
    incq %rsi
    jmp L1_tail_check
L1_next_i:
    incq %rcx
    movq %rdx, %rdx            # reset rdx? Actually rdx holds i*row_stride; we need original row_stride again
    movq %rbx, %rdx            # restore row_stride? no, we saved row_stride in rdx but overwrote it. We must restore.
    # We need to keep original row_stride. Let's fix: use a different register for row stride.
    # At this point we have rdx = row_stride originally, but we overwrote it inside loop. We'll recompute each i.
    # Actually the imulq %rcx, %rdx already multiplied by i, so rdx is wrong now.
    # Better: keep row_stride in a callee-saved reg. Let's use r14? w base. No.
    # We'll just recompute row stride each iteration from n.
    movq 0(%rsp), %rsi         # get n from stack? No. We have n in rbx.
    movq %rbx, %rdx
    shlq $3, %rdx              # row_stride = n*8
    jmp L1_outer
L1_done:

    # -------------------------------------------------------------
    # Loop 2: x[i] += beta * sum_j(A[j*n+i]*y[j])  (restructured as for j, update all i)
    xorq %rcx, %rcx           # j = 0
L2_outer:
    cmpq %rbx, %rcx
    jge L2_done
    # load y[j]
    movq (%r14,%rcx,8), %xmm0
    mulsd %xmm14, %xmm0
    vbroadcastsd %xmm0, %ymm15   # scalar = beta*y[j]
    # Row base = A + j*n
    movq %r12, %rax
    imulq %rcx, %rdx             # rdx = j*row_stride, but rdx is actually row_stride? we need to maintain.
    # Fix: keep row_stride in rdx and multiply into a separate reg
    movq %rbx, %rsi
    shlq $3, %rsi                # rsi = row_stride = n*8
    imulq %rcx, %rsi
    addq %rsi, %rax              # rax = A + j*row_stride
    xorq %rdi, %rdi              # i = 0
L2_inner:
    cmpq %rbx, %rdi
    jge L2_next_j
    # vector part
    vmovapd (%rax,%rdi,8), %ymm0     # A[j*n+i..i+3]
    vmovapd (%r13,%rdi,8), %ymm1     # x[i..i+3]
    vmulpd %ymm15, %ymm0, %ymm0
    vaddpd %ymm0, %ymm1, %ymm1
    vmovapd %ymm1, (%r13,%rdi,8)
    addq $4, %rdi
    cmpq %rbx, %rdi
    jl L2_inner
    # scalar tail
L2_tail:
    cmpq %rbx, %rdi
    jge L2_next_j
    movq (%rax,%rdi,8), %xmm0
    movq (%r13,%rdi,8), %xmm1
    mulsd %xmm15, %xmm0          # scalar is in low word of ymm15  
    addsd %xmm0, %xmm1
    movq %xmm1, (%r13,%rdi,8)
    incq %rdi
    jmp L2_tail
L2_next_j:
    incq %rcx
    jmp L2_outer
L2_done:

    # -------------------------------------------------------------
    # Loop 3: x[i] += z[i]
    xorq %rcx, %rcx
L3:
    cmpq %rbx, %rcx
    jge L3_done
    # vector part
    leaq (%r13,%rcx,8), %rax
    leaq (%rsi,%rcx,8), %rdx     # rsi is z base
    vmovapd (%rax), %ymm0
    vmovapd (%rdx), %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vmovapd %ymm0, (%rax)
    addq $4, %rcx
    cmpq %rbx, %rcx
    jl L3
    # scalar tail
L3_tail:
    cmpq %rbx, %rcx
    jge L3_done
    movq (%r13,%rcx,8), %xmm0
    movq (%rsi,%rcx,8), %xmm1
    addsd %xmm0, %xmm1
    movq %xmm1, (%r13,%rcx,8)
    incq %rcx
    jmp L3_tail
L3_done:

    # -------------------------------------------------------------
    # Loop 4: w[i] += alpha * sum_j(A[i*n+j]*x[j])
    xorq %rcx, %rcx           # i = 0
L4_outer:
    cmpq %rbx, %rcx
    jge L4_done
    # Row base = A + i*row_stride
    movq %r12, %rax
    movq %rbx, %rsi
    shlq $3, %rsi              # row_stride = n*8
    imulq %rcx, %rsi
    addq %rsi, %rax            # rax = A row i

    # Initialize accumulator to 0
    vxorps %ymm15, %ymm15, %ymm15

    xorq %rdi, %rdi            # j = 0
L4_inner:
    cmpq %rbx, %rdi
    jge L4_acc
    # vector part
    vmovapd (%rax,%rdi,8), %ymm0    # A[i*n+j..j+3]
    vmovapd (%r13,%rdi,8), %ymm1    # x[j..j+3]
    vmulpd %ymm13, %ymm0, %ymm0     # alpha*A
    vmulpd %ymm0, %ymm1, %ymm0      # alpha*A*x
    vaddpd %ymm0, %ymm15, %ymm15
    addq $4, %rdi
    cmpq %rbx, %rdi
    jl L4_inner
    # scalar tail
L4_tail:
    cmpq %rbx, %rdi
    jge L4_acc
    movq (%rax,%rdi,8), %xmm0
    movq (%r13,%rdi,8), %xmm1
    mulsd %xmm13, %xmm0
    mulsd %xmm0, %xmm1
    vaddsd %xmm1, %xmm15, %xmm15   # accumulate scalar into low of ymm15
    incq %rdi
    jmp L4_tail
L4_acc:
    # Horizontal add ymm15 to get sum of 4 lanes
    vextractf128 $1, %ymm15, %xmm0
    vaddpd %xmm0, %xmm15, %xmm2    # xmm2 = low128 + high128
    vhaddpd %xmm2, %xmm2, %xmm3    # horizontal add
    # xmm3[0] = sum
    movq (%r11,%rcx,8), %xmm1      # w[i]
    addsd %xmm3, %xmm1
    movq %xmm1, (%r11,%rcx,8)      # store w[i]
    incq %rcx
    jmp L4_outer
L4_done:

    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
