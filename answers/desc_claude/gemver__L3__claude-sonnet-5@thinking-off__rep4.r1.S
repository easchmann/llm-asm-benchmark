.text
.globl gemver
.type gemver,@function

gemver:
    # Args: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # stack (at entry, before any push): [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # after 6 pushes, return address is at 48(%rsp)
    # original stack args were at 8,16,24,32 relative to original rsp
    # original rsp = current rsp + 48 + 8 (ret addr already counted) ... let's compute directly:
    # At entry (before pushes), stack layout: [rsp+0]=ret, [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z
    # After 6 pushes, rsp decreased by 48, so ret is now at 48(%rsp), w at 56(%rsp), x at 64(%rsp), y at 72(%rsp), z at 80(%rsp)

    mov %rdi, %r15          # n
    test %r15, %r15
    jle .Ldone

    mov %rsi, %r12          # A
    mov %rdx, %rbx          # u1
    mov %rcx, %r13          # v1
    mov %r8,  %r14          # u2
    mov %r9,  %rbp          # v2

    mov 56(%rsp), %r8       # w
    mov 64(%rsp), %r9       # x
    mov 72(%rsp), %r10      # y
    mov 80(%rsp), %r11      # z

    sub $48, %rsp
    movsd %xmm0, 0(%rsp)    # alpha
    movsd %xmm1, 8(%rsp)    # beta
    mov %r8, 16(%rsp)       # w
    mov %r9, 24(%rsp)       # x
    mov %r10, 32(%rsp)      # y
    mov %r11, 40(%rsp)      # z

    ########################################################
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    ########################################################
    xor %rcx, %rcx          # i = 0
.Lphase1_i:
    cmp %r15, %rcx
    jge .Lphase1_done

    movsd (%rbx,%rcx,8), %xmm2   # u1[i]
    movsd (%r14,%rcx,8), %xmm3   # u2[i]
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    mov %rcx, %rax
    imul %r15, %rax
    lea (%r12,%rax,8), %rsi      # row pointer A[i*n]

    xor %rdx, %rdx                # j = 0
    mov %r15, %r9
    sub $3, %r9                   # n-3, for bound check with +4
.Lphase1_j_vec:
    cmp %r9, %rdx
    jge .Lphase1_j_scalar
    vmovupd (%r13,%rdx,8), %ymm4   # v1[j..j+3]
    vmovupd (%rbp,%rdx,8), %ymm5   # v2[j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd (%rsi,%rdx,8), %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%rsi,%rdx,8)
    add $4, %rdx
    jmp .Lphase1_j_vec
.Lphase1_j_scalar:
    cmp %r15, %rdx
    jge .Lphase1_j_done
    movsd (%r13,%rdx,8), %xmm4
    movsd (%rbp,%rdx,8), %xmm5
    mulsd %xmm2, %xmm4
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    movsd (%rsi,%rdx,8), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, (%rsi,%rdx,8)
    inc %rdx
    jmp .Lphase1_j_scalar
.Lphase1_j_done:
    inc %rcx
    jmp .Lphase1_i
.Lphase1_done:

    ########################################################
    # Phase 2: x[i] += beta * sum_j A[j][i]*y[j] + z[i]
    ########################################################
    mov 24(%rsp), %rdi   # x
    mov 32(%rsp), %rsi   # y
    movsd 8(%rsp), %xmm0 # beta

    xor %rcx, %rcx        # j = 0
.Lphase2_j:
    cmp %r15, %rcx
    jge .Lphase2_done

    mov %rcx, %rax
    imul %r15, %rax
    lea (%r12,%rax,8), %r8     # A row j pointer

    movsd (%rsi,%rcx,8), %xmm2   # y[j]
    mulsd %xmm0, %xmm2           # beta*y[j]
    vbroadcastsd %xmm2, %ymm2

    xor %rdx, %rdx
    mov %r15, %r9
    sub $3, %r9
.Lphase2_i_vec:
    cmp %r9, %rdx
    jge .Lphase2_i_scalar
    vmovupd (%r8,%rdx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%rdi,%rdx,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rdx,8)
    add $4, %rdx
    jmp .Lphase2_i_vec
.Lphase2_i_scalar:
    cmp %r15, %rdx
    jge .Lphase2_i_done
    movsd (%r8,%rdx,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%rdi,%rdx,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rdi,%rdx,8)
    inc %rdx
    jmp .Lphase2_i_scalar
.Lphase2_i_done:
    inc %rcx
    jmp .Lphase2_j
.Lphase2_done:

    # add z to x
    mov 40(%rsp), %rsi    # z
    xor %rdx, %rdx
    mov %r15, %r9
    sub $3, %r9
.Lphase2_z_vec:
    cmp %r9, %rdx
    jge .Lphase2_z_scalar
    vmovupd (%rdi,%rdx,8), %ymm3
    vmovupd (%rsi,%rdx,8), %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi,%rdx,8)
    add $4, %rdx
    jmp .Lphase2_z_vec
.Lphase2_z_scalar:
    cmp %r15, %rdx
    jge .Lphase2_z_done
    movsd (%rdi,%rdx,8), %xmm3
    movsd (%rsi,%rdx,8), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rdi,%rdx,8)
    inc %rdx
    jmp .Lphase2_z_scalar
.Lphase2_z_done:

    ########################################################
    # Phase 3: w[i] += alpha * sum_j A[i][j]*x[j]
    ########################################################
    mov 16(%rsp), %r8    # w
    movsd 0(%rsp), %xmm0 # alpha

    xor %rcx, %rcx        # i = 0
.Lphase3_i:
    cmp %r15, %rcx
    jge .Lphase3_done

    mov %rcx, %rax
    imul %r15, %rax
    lea (%r12,%rax,8), %rsi    # A row i

    vxorpd %ymm5, %ymm5, %ymm5  # accumulator vector
    xorpd %xmm6, %xmm6          # scalar accumulator

    xor %rdx, %rdx
    mov %r15, %r9
    sub $3, %r9
.Lphase3_j_vec:
    cmp %r9, %rdx
    jge .Lphase3_j_scalar
    vmovupd (%rsi,%rdx,8), %ymm3
    vmovupd (%rdi,%rdx,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm5, %ymm5
    add $4, %rdx
    jmp .Lphase3_j_vec
.Lphase3_j_scalar:
    cmp %r15, %rdx
    jge .Lphase3_hreduce
    movsd (%rsi,%rdx,8), %xmm3
    movsd (%rdi,%rdx,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm6
    inc %rdx
    jmp .Lphase3_j_scalar
.Lphase3_hreduce:
    vextractf128 $1, %ymm5, %xmm4
    vaddpd %xmm4, %xmm5, %xmm5
    haddpd %xmm5, %xmm5
    addsd %xmm6, %xmm5

    mulsd %xmm0, %xmm5          # alpha * sum
    movsd (%r8,%rcx,8), %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%r8,%rcx,8)

    inc %rcx
    jmp .Lphase3_i
.Lphase3_done:

    add $48, %rsp

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size gemver, .-gemver
