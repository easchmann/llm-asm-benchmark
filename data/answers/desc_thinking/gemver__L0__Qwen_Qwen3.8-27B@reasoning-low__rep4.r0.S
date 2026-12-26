.text
.globl gemver
.type gemver, @function

# System V ABI argument mapping:
#   rdi=n  rsi=A  rdx=u1  rcx=v1  r8=u2  r9=v2
#   [orig_rsp+8]=w  [orig_rsp+16]=x  [orig_rsp+24]=y  [orig_rsp+32]=z
#   xmm0=alpha  xmm1=beta

gemver:
    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 128

    # Save arguments to stack slots (callee-saved regs for pointers)
    mov     [rbp-8], rdi              # n
    vmovsd  [rbp-16], xmm0            # alpha
    vmovsd  [rbp-24], xmm1            # beta
    mov     r12, rsi                  # A
    mov     r13, rdx                  # u1
    mov     r14, rcx                  # v1
    mov     r15, r8                   # u2
    mov     [rbp-32], r9              # v2
    mov     [rbp-40], [rbp+16]       # w
    mov     [rbp-48], [rbp+24]       # x
    mov     [rbp-56], [rbp+32]       # y
    mov     [rbp-64], [rbp+40]       # z

    mov     rax, [rbp-8]
    test    rax, rax
    jz      .done

    ############################################################
    # LOOP 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Vectorized over j (4 doubles at a time with AVX)
    ############################################################
    mov     rsi, [rbp-8]              # rsi = n
    mov     rax, 0                    # i = 0

.L1_outer:
    # Broadcast u1[i] and u2[i]
    vbroadcastsd ymm0, [r13 + rax*8]
    vbroadcastsd ymm1, [r15 + rax*8]
    # Scalar copies for remainder
    vmovsd   xmm5, [r13 + rax*8]
    vmovsd   xmm6, [r15 + rax*8]

    # Row pointer: &A[i*n]
    mov     rdx, [rbp-8]
    imul    rdx, rax
    lea     r8, [r12 + rdx*8]

    # Vectorized inner loop
    mov     rcx, 0
    mov     rdx, [rbp-8]
    lea     r9, [rdx*8]
    and     r9, 248                   # (n/4)*32

.L1_vec:
    cmp     rcx, r9
    jge     .L1_vec_done
    vmovupd ymm2, [r14 + rcx]         # v1[j..j+3]
    mov     rdx, [rbp-32]
    vmovupd ymm3, [rdx + rcx]         # v2[j..j+3]
    vmovupd ymm4, [r8 + rcx]          # A[i*n+j .. i*n+j+3]
    vmulpd  ymm2, ymm2, ymm0         # v1 * u1[i]
    vmulpd  ymm3, ymm3, ymm1         # v2 * u2[i]
    vaddpd  ymm4, ymm4, ymm2
    vaddpd  ymm4, ymm4, ymm3
    vmovupd [r8 + rcx], ymm4
    add     rcx, 32
    jmp     .L1_vec

.L1_vec_done:
    shr     rcx, 3                    # element index
.L1_scalar:
    mov     rdx, [rbp-8]
    cmp     rcx, rdx
    jge     .L1_next_i
    vmovsd  xmm7, [r14 + rcx*8]
    vmulpd  xmm7, xmm7, xmm5
    mov     rdx, [rbp-32]
    vmovsd  xmm8, [rdx + rcx*8]
    vmulpd  xmm8, xmm8, xmm6
    vaddpd  xmm7, xmm7, xmm8
    vaddsd  [r8 + rcx*8], [r8 + rcx*8], xmm7
    inc     rcx
    jmp     .L1_scalar

.L1_next_i:
    inc     rax
    cmp     rax, rsi
    jl      .L1_outer

    ############################################################
    # LOOP 2: x[i] += beta * A[j*n+i] * y[j]
    # Rewritten: for j: for i: x[i] += (beta*y[j]) * A[j*n+i]
    # Vectorized over i
    ############################################################
    mov     rax, 0                    # j = 0

.L2_outer:
    # Compute beta * y[j] and broadcast
    mov     rdx, [rbp-56]
    vmovsd  xmm5, [rdx + rax*8]
    vmulpd  xmm5, xmm5, [rbp-24]     # beta * y[j]
    vbroadcastsd ymm0, xmm5

    # Row pointer: &A[j*n]
    mov     rdx, [rbp-8]
    imul    rdx, rax
    lea     r8, [r12 + rdx*8]

    mov     r9, [rbp-48]             # x

    # Vectorized inner loop over i
    mov     rcx, 0
    mov     rdx, [rbp-8]
    lea     r10, [rdx*8]
    and     r10, 248

.L2_vec:
    cmp     rcx, r10
    jge     .L2_vec_done
    vmovupd ymm1, [r8 + rcx]         # A[j*n + i..i+3]
    vmulpd  ymm1, ymm1, ymm0         # (beta*y[j]) * A[j*n+i..]
    vmovupd ymm2, [r9 + rcx]         # x[i..i+3]
    vaddpd  ymm2, ymm2, ymm1
    vmovupd [r9 + rcx], ymm2
    add     rcx, 32
    jmp     .L2_vec

.L2_vec_done:
    shr     rcx, 3
.L2_scalar:
    mov     rdx, [rbp-8]
    cmp     rcx, rdx
    jge     .L2_next_j
    vmovsd  xmm7, [r8 + rcx*8]
    vmulpd  xmm7, xmm7, xmm5
    vaddsd  [r9 + rcx*8], [r9 + rcx*8], xmm7
    inc     rcx
    jmp     .L2_scalar

.L2_next_j:
    inc     rax
    cmp     rax, rsi
    jl      .L2_outer

    ############################################################
    # LOOP 3: x[i] += z[i]
    ############################################################
    mov     r9, [rbp-48]             # x
    mov     r10, [rbp-64]            # z
    mov     rdx, 0
    mov     rax, [rbp-8]
    lea     rcx, [rax*8]
    and     rcx, 248

.L3_vec:
    cmp     rdx, rcx
    jge     .L3_vec_done
    vmovupd ymm0, [r9 + rdx]
    vmovupd ymm1, [r10 + rdx]
    vaddpd  ymm0, ymm0, ymm1
    vmovupd [r9 + rdx], ymm0
    add     rdx, 32
    jmp     .L3_vec

.L3_vec_done:
    shr     rdx, 3
.L3_scalar:
    mov     rax, [rbp-8]
    cmp     rdx, rax
    jge     .L3_done
    vmovsd  xmm0, [r10 + rdx*8]
    vaddsd  [r9 + rdx*8], [r9 + rdx*8], xmm0
    inc     rdx
    jmp     .L3_scalar

.L3_done:

    ############################################################
    # LOOP 4: w[i] += alpha * sum_j(A[i*n+j] * x[j])
    # Vectorized over j, horizontal sum at end of each row
    ############################################################
    mov     r9, [rbp-48]             # x
    mov     r10, [rbp-40]            # w
    mov     rax, 0                   # i = 0

.L4_outer:
    # Row pointer: &A[i*n]
    mov     rdx, [rbp-8]
    imul    rdx, rax
    lea     r8, [r12 + rdx*8]

    # Zero accumulator
    vxorpd  ymm0, ymm0, ymm0

    # Vectorized inner loop over j
    mov     rcx, 0
    mov     rdx, [rbp-8]
    lea     r11, [rdx*8]
    and     r11, 248

.L4_vec:
    cmp     rcx, r11
    jge     .L4_vec_done
    vmovupd ymm1, [r8 + rcx]         # A[i*n + j..j+3]
    vmovupd ymm2, [r9 + rcx]         # x[j..j+3]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     rcx, 32
    jmp     .L4_vec

.L4_vec_done:
    # Horizontal sum: ymm0 = [d0,d1,d2,d3] -> scalar sum
    vextractf128 xmm1, ymm0, 1
    vpaddsd  xmm0, xmm0, xmm1        # [d0+d2, d1+d3]
    movhlps  xmm1, xmm0              # [d1+d3, d1+d3]
    vpaddsd  xmm0, xmm0, xmm1        # [sum, sum]

    # Scalar remainder
    shr     rcx, 3
.L4_scalar:
    mov     rdx, [rbp-8]
    cmp     rcx, rdx
    jge     .L4_finish
    vmulsd  xmm1, [r8 + rcx*8], [r9 + rcx*8]
    vaddsd  xmm0, xmm0, xmm1
    inc     rcx
    jmp     .L4_scalar

.L4_finish:
    # w[i] += alpha * dot
    vmulsd  xmm0, xmm0, [rbp-16]
    vaddsd  [r10 + rax*8], [r10 + rax*8], xmm0

    inc     rax
    mov     rdx, [rbp-8]
    cmp     rax, rdx
    jl      .L4_outer

.done:
    add     rsp, 128
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    ret

.size gemver, .-gemver
