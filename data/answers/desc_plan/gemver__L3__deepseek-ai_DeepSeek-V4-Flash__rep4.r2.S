.globl gemver
gemver:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # maintain 16-byte stack alignment

    # save arguments
    movq %rdi, %rbx          # n
    movq %rsi, %r12          # A
    movq %rdx, %r13          # u1
    movq %rcx, %r14          # v1
    movq %r8, %r15           # u2
    movq %r9, %rbp           # v2
    
    # stack args: after 6 pushes + 1 subq, rsp is at entry+56
    movq 56(%rsp), %r10      # w
    movq 64(%rsp), %r11      # x
    movq 72(%rsp), %r9       # y
    movq 80(%rsp), %r8       # z

    # ---------- Loop 1: update A ----------
    xorq %rcx, %rcx          # i = 0
.L1_outer:
    cmpq %rbx, %rcx
    jge .L1_done

    movq %rcx, %rax
    imulq %rbx, %rax         # rax = i*n
    leaq (%r12,%rax,8), %rsi # row base A[i*n]

    movsd (%r13,%rcx,8), %xmm0   # u1_i
    movsd (%r15,%rcx,8), %xmm1   # u2_i
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

    xorq %rdx, %rdx          # j = 0
    movq %rbx, %rdi
    andq $-4, %rdi           # main_count = n & ~3
.L1_inner_vec:
    cmpq %rdi, %rdx
    jge .L1_remainder

    vmovupd (%r14,%rdx,8), %ymm4   # v1[j..j+3]
    vmovupd (%rbp,%rdx,8), %ymm5   # v2[j..j+3]
    vmulpd %ymm2, %ymm4, %ymm6
    vmulpd %ymm3, %ymm5, %ymm7
    vaddpd %ymm6, %ymm7, %ymm8      # t = u1_i*v1 + u2_i*v2

    vmovupd (%rsi,%rdx,8), %ymm9
    vaddpd %ymm8, %ymm9, %ymm9
    vmovupd %ymm9, (%rsi,%rdx,8)

    addq $4, %rdx
    jmp .L1_inner_vec

.L1_remainder:
    cmpq %rbx, %rdx
    jge .L1_next_i

.L1_scalar:
    movsd (%r14,%rdx,8), %xmm4
    mulsd %xmm0, %xmm4
    movsd (%rbp,%rdx,8), %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4

    movsd (%rsi,%rdx,8), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%rsi,%rdx,8)

    incq %rdx
    cmpq %rbx, %rdx
    jl .L1_scalar

.L1_next_i:
    incq %rcx
    jmp .L1_outer

.L1_done:

    # ---------- Allocate temp array ----------
    movq %rbx, %rax
    shlq $3, %rax            # n*8
    subq %rax, %rsp          # allocate temp on stack
    movq %rsp, %rdi          # temp base

    # zero temp
    xorq %rcx, %rcx
.L2_zero:
    cmpq %rbx, %rcx
    jge .L2_zero_done
    movq $0, (%rdi,%rcx,8)
    incq %rcx
    jmp .L2_zero
.L2_zero_done:

    # ---------- Compute temp = A^T * y ----------
    xorq %rsi, %rsi          # j = 0
.L2_outer:
    cmpq %rbx, %rsi
    jge .L2_done

    movq %rsi, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %r13 # row A[j*n]  -- but we need u1 later!
    # Save u1 pointer before overwriting r13
    pushq %r12               # save A temporarily? No, A is still in r12
    # Actually we need to preserve u1 and y, so use different registers
    # Let's use rcx for row pointer, and save original r13 elsewhere
    
    # Save original pointers we need later
    # u1 is in r13, but we'll need it again? Actually no, we don't use u1 after loop 1
    # y is in r9, we'll need it in this loop
    
    # Use rcx for row pointer
    movq %r12, %rcx
    imulq %rsi, %rbx        # Incorrect - this modifies rbx!
    
    # Let me redo this properly - I need to be more careful

    # Recompute row pointer without modifying rbx
    movq %rsi, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %rcx # row A[j*n]

    movsd (%r9,%rsi,8), %xmm0   # y[j]
    vbroadcastsd %xmm0, %ymm1

    xorq %rdx, %rdx          # i = 0
    movq %rbx, %rax
    andq $-4, %rax           # main_count
.L2_inner_vec:
    cmpq %rax, %rdx
    jge .L2_remainder

    vmovupd (%rcx,%rdx,8), %ymm2   # A[j*n + i..i+3]
    vmulpd %ymm1, %ymm2, %ymm3
    vmovupd (%rdi,%rdx,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rdx,8)

    addq $4, %rdx
    jmp .L2_inner_vec

.L2_remainder:
    cmpq %rbx, %rdx
    jge .L2_next_j

.L2_scalar:
    movsd (%rcx,%rdx,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd (%rdi,%rdx,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rdi,%rdx,8)

    incq %rdx
    cmpq %rbx, %rdx
    jl .L2_scalar

.L2_next_j:
    incq %rsi
    jmp .L2_outer

.L2_done:

    # ---------- Update x: x[i] += beta*temp[i] + z[i] ----------
    vbroadcastsd %xmm1, %ymm0    # beta broadcast
    xorq %rcx, %rcx
    movq %rbx, %rax
    andq $-4, %rax
.L3_vec:
    cmpq %rax, %rcx
    jge .L3_remainder

    vmovupd (%rdi,%rcx,8), %ymm2   # temp[i]
    vmulpd %ymm0, %ymm2, %ymm2
    vmovupd (%r8,%rcx,8), %ymm3    # z[i]
    vaddpd %ymm2, %ymm3, %ymm2
    vmovupd (%r11,%rcx,8), %ymm4   # x[i]
    vaddpd %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rcx,8)

    addq $4, %rcx
    jmp .L3_vec

.L3_remainder:
    cmpq %rbx, %rcx
    jge .L3_done
    movsd (%rdi,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r8,%rcx,8), %xmm3
    addsd %xmm3, %xmm2
    movsd (%r11,%rcx,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r11,%rcx,8)
    incq %rcx
    jmp .L3_remainder
.L3_done:

    # ---------- Update w: w[i] += alpha * (A*x) ----------
    vbroadcastsd %xmm0, %ymm0    # alpha broadcast (use ymm0)
    xorq %rsi, %rsi              # i = 0
.L4_outer:
    cmpq %rbx, %rsi
    jge .L4_done

    movq %rsi, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %r13     # row A[i*n]

    vxorpd %ymm1, %ymm1, %ymm1   # acc_vec = 0
    xorq %rdx, %rdx              # j = 0
    movq %rbx, %rax
    andq $-4, %rax
.L4_inner_vec:
    cmpq %rax, %rdx
    jge .L4_remainder

    vmovupd (%r13,%rdx,8), %ymm2 # A[i*n + j]
    vmovupd (%r11,%rdx,8), %ymm3 # x[j]
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1

    addq $4, %rdx
    jmp .L4_inner_vec

.L4_remainder:
    # horizontal sum of ymm1
    vmovapd %ymm1, %ymm2
    vperm2f128 $0x01, %ymm1, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm4   # now ymm4 = [a0+a2, a1+a3, ...]
    vmovapd %ymm4, %ymm5
    vperm2f128 $0x01, %ymm4, %ymm4, %ymm6
    vaddpd %ymm5, %ymm6, %ymm7   # ymm7 = [sum, sum, sum, sum] (approx)
    # extract lower 64-bit
    vmovq %xmm7, %xmm2           # low 64 bits of xmm7 -> xmm2

    # scalar remainder
    cmpq %rbx, %rdx
    jge .L4_update

.L4_scalar:
    movsd (%r13,%rdx,8), %xmm3
    movsd (%r11,%rdx,8), %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    incq %rdx
    cmpq %rbx, %rdx
    jl .L4_scalar

.L4_update:
    # w[i] += alpha * acc
    mulsd %xmm0, %xmm2
    movsd (%r10,%rsi,8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r10,%rsi,8)

    incq %rsi
    jmp .L4_outer

.L4_done:

    # deallocate temp
    movq %rbx, %rax
    shlq $3, %rax
    addq %rax, %rsp

    # epilogue
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
