.globl gemver
gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Save original arguments
    movq %rdi, %rbx              # rbx = n
    vmovapd %xmm0, %xmm12        # xmm12 = alpha
    vmovapd %xmm1, %xmm13        # xmm13 = beta

    # Load stack arguments (after 6 pushes + 8 sub = 56 bytes)
    movq 64(%rsp), %r10          # r10 = u2
    movq 72(%rsp), %r11          # r11 = v2
    movq 80(%rsp), %r12          # r12 = w
    movq 88(%rsp), %r13          # r13 = x
    movq 96(%rsp), %r14          # r14 = y
    movq 104(%rsp), %r15         # r15 = z

    # === Loop 1: A += u1[i]*v1[j] + u2[i]*v2[j] ===
    xorq %rax, %rax              # i = 0
.L1_outer:
    cmpq %rbx, %rax
    jge .L1_done

    # broadcast u1[i], u2[i]
    vbroadcastsd (%r8,%rax,8), %ymm0
    vbroadcastsd (%r10,%rax,8), %ymm1

    # row base pointer: rcx + i*n*8
    movq %rax, %rdx
    imulq %rbx, %rdx
    shlq $3, %rdx
    leaq (%rcx,%rdx), %rsi      # rsi = &A[i*n]

    xorq %rdx, %rdx              # j = 0
.L1_inner:
    cmpq %rbx, %rdx
    jge .L1_rem_start
    leaq (%rsi,%rdx,8), %rdi     # address of A[i*n+j]
    vmovupd (%rdi), %ymm2        # A[j..j+3]
    vmovupd (%r9,%rdx,8), %ymm3  # v1[j..j+3]
    vmovupd (%r11,%rdx,8), %ymm4 # v2[j..j+3]
    vmulpd %ymm0, %ymm3, %ymm5   # u1[i]*v1
    vmulpd %ymm1, %ymm4, %ymm6   # u2[i]*v2
    vaddpd %ymm5, %ymm6, %ymm7
    vaddpd %ymm2, %ymm7, %ymm8
    vmovupd %ymm8, (%rdi)
    addq $4, %rdx
    jmp .L1_inner

.L1_rem_start:
    movq %rbx, %rdx
    andq $-4, %rdx               # j_start = (n & ~3)
.L1_rem:
    cmpq %rbx, %rdx
    jge .L1_next_i
    leaq (%rsi,%rdx,8), %rdi
    vmovsd (%rdi), %xmm3
    vmovsd (%r9,%rdx,8), %xmm4
    vmovsd (%r11,%rdx,8), %xmm5
    vfmadd231sd %xmm0, %xmm4, %xmm3
    vfmadd231sd %xmm1, %xmm5, %xmm3
    vmovsd %xmm3, (%rdi)
    incq %rdx
    jmp .L1_rem

.L1_next_i:
    incq %rax
    jmp .L1_outer
.L1_done:

    # === Loop 2: x[i] += beta * sum_j A[j*n+i]*y[j] ===
    xorq %rax, %rax              # j = 0
.L2_outer:
    cmpq %rbx, %rax
    jge .L2_done

    # beta * y[j]
    vmovsd (%r14,%rax,8), %xmm0
    vmulsd %xmm13, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    # base = &A[j*n]
    movq %rax, %rdx
    imulq %rbx, %rdx
    shlq $3, %rdx
    leaq (%rcx,%rdx), %rsi

    xorq %rdx, %rdx              # i = 0
.L2_inner:
    cmpq %rbx, %rdx
    jge .L2_rem_start
    leaq (%rsi,%rdx,8), %rdi     # &A[j*n+i]
    vmovupd (%rdi), %ymm1        # A[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm2   # beta*y[j]*A
    vmovupd (%r13,%rdx,8), %ymm3 # x[i..i+3]
    vaddpd %ymm3, %ymm2, %ymm4
    vmovupd %ymm4, (%r13,%rdx,8)
    addq $4, %rdx
    jmp .L2_inner

.L2_rem_start:
    movq %rbx, %rdx
    andq $-4, %rdx
.L2_rem:
    cmpq %rbx, %rdx
    jge .L2_next_j
    leaq (%rsi,%rdx,8), %rdi
    vmovsd (%rdi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm2
    vmovsd (%r13,%rdx,8), %xmm3
    vaddsd %xmm3, %xmm2, %xmm4
    vmovsd %xmm4, (%r13,%rdx,8)
    incq %rdx
    jmp .L2_rem

.L2_next_j:
    incq %rax
    jmp .L2_outer
.L2_done:

    # === Loop 3: x[i] += z[i] ===
    xorq %rax, %rax
.L3_loop:
    cmpq %rbx, %rax
    jge .L3_rem_start
    vmovupd (%r13,%rax,8), %ymm0
    vmovupd (%r15,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq $4, %rax
    jmp .L3_loop
.L3_rem_start:
    movq %rbx, %rax
    andq $-4, %rax
.L3_rem:
    cmpq %rbx, %rax
    jge .L3_done
    vmovsd (%r13,%rax,8), %xmm0
    vmovsd (%r15,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r13,%rax,8)
    incq %rax
    jmp .L3_rem
.L3_done:

    # === Loop 4: w[i] += alpha * sum_j A[i*n+j]*x[j] ===
    xorq %rax, %rax              # i = 0
.L4_outer:
    cmpq %rbx, %rax
    jge .L4_done

    # row base
    movq %rax, %rdx
    imulq %rbx, %rdx
    shlq $3, %rdx
    leaq (%rcx,%rdx), %rsi

    vxorpd %ymm8, %ymm8, %ymm8  # accumulator = 0

    xorq %rdx, %rdx              # j = 0
.L4_inner:
    cmpq %rbx, %rdx
    jge .L4_finish_inner
    leaq (%rsi,%rdx,8), %rdi
    vmovupd (%rdi), %ymm0        # A[..]
    vmovupd (%r13,%rdx,8), %ymm1 # x[..]
    vmulpd %ymm1, %ymm0, %ymm2
    vaddpd %ymm8, %ymm2, %ymm8
    addq $4, %rdx
    jmp .L4_inner

.L4_finish_inner:
    # horizontal add ymm8 -> xmm
    vextractf128 $1, %ymm8, %xmm9
    vaddpd %xmm9, %xmm8, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # remainder scalar
    movq %rbx, %rdx
    andq $-4, %rdx
.L4_rem:
    cmpq %rbx, %rdx
    jge .L4_apply
    leaq (%rsi,%rdx,8), %rdi
    vmovsd (%rdi), %xmm1
    vmovsd (%r13,%rdx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    incq %rdx
    jmp .L4_rem

.L4_apply:
    vmulsd %xmm12, %xmm0, %xmm0
    vmovsd (%r12,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r12,%rax,8)

    incq %rax
    jmp .L4_outer
.L4_done:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
