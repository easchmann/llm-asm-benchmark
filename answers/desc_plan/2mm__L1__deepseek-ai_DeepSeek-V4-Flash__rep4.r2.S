.globl mm2
.text

mm2:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # store alpha and beta
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)

    # load B, C, D
    # stack layout after pushes+sub: 
    # rsp+0: alpha, rsp+8: beta, rsp+16: tmp, rsp+24: A (saved)
    # rsp+32..39: (spare) 
    # original stack args: [rsp+64] = B, [rsp+72] = C, [rsp+80] = D
    movq 64(%rsp), %r10   # B
    movq 72(%rsp), %r11   # C
    movq 80(%rsp), %r12   # D

    # save tmp and A
    movq %r8, 16(%rsp)    # tmp
    movq %r9, 24(%rsp)    # A

    # move loop bounds to callee-saved regs
    movq %rdi, %r13       # ni
    movq %rsi, %r14       # nj
    movq %rdx, %r15       # nk
    movq %rcx, %rbx       # nl

    # ---------------- Phase 1: tmp = alpha * A * B ----------------
    xorq %r8, %r8         # i = 0
.L1_i:
    cmpq %r13, %r8
    jge .L1_end

    # row offset i*nj (in elements)
    movq %r8, %rax
    imulq %r14, %rax
    movq %rax, %rbp       # use rbp for i*nj (element)

    # zero tmp row (vector 4 doubles, then scalar tail)
    movq 16(%rsp), %r9    # tmp base
    xorq %rcx, %rcx       # j = 0
.L1_zero_loop:
    cmpq %r14, %rcx
    jge .L1_zero_done
    leaq (%r9,%rbp,8), %rdi
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq $4, %rcx
    jmp .L1_zero_loop
.L1_zero_done:

    # Handle possible scalar zero tail (nj % 4)
    movq %r14, %rax
    andq $3, %rax
    jz .L1_zero_tail_done
    movq %r14, %rcx
    subq %rax, %rcx       # start index for scalar tail
.L1_zero_tail:
    cmpq %r14, %rcx
    jge .L1_zero_tail_done
    leaq (%r9,%rbp,8), %rdi
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp .L1_zero_tail
.L1_zero_tail_done:

    # k loop
    xorq %rdx, %rdx       # k = 0
.L1_k:
    cmpq %r15, %rdx
    jge .L1_k_done

    # a_val = A[i][k]
    movq 24(%rsp), %rsi   # A base
    movq %r8, %rax
    imulq %r15, %rax
    addq %rdx, %rax
    vmovsd (%rsi,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # j vector loop (4 doubles)
    xorq %rcx, %rcx       # j = 0
.L1_j_vec:
    cmpq %r14, %rcx
    jge .L1_j_vec_done
    leaq (%r9,%rbp,8), %rdi    # tmp row
    movq %rdx, %rax
    imulq %r14, %rax           # k*nj (element)
    leaq (%r10,%rax,8), %rsi   # B row
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%rdi,%rcx,8), %ymm0
    vaddpd %ymm0, %ymm2, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq $4, %rcx
    jmp .L1_j_vec
.L1_j_vec_done:

    # scalar tail for nj % 4
    movq %r14, %rax
    andq $3, %rax
    jz .L1_j_tail_done
    movq %r14, %rcx
    subq %rax, %rcx
.L1_j_tail:
    cmpq %r14, %rcx
    jge .L1_j_tail_done
    leaq (%r9,%rbp,8), %rdi
    movq %rdx, %rax
    imulq %r14, %rax
    leaq (%r10,%rax,8), %rsi
    vmovsd (%rsi,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%rdi,%rcx,8), %xmm0
    vaddsd %xmm0, %xmm2, %xmm0
    vmovsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp .L1_j_tail
.L1_j_tail_done:

    incq %rdx
    jmp .L1_k
.L1_k_done:

    # multiply entire tmp row by alpha
    movsd 0(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0
    xorq %rcx, %rcx
.L1_alpha_vec:
    cmpq %r14, %rcx
    jge .L1_alpha_vec_done
    leaq (%r9,%rbp,8), %rdi
    vmovupd (%rdi,%rcx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rcx,8)
    addq $4, %rcx
    jmp .L1_alpha_vec
.L1_alpha_vec_done:

    # scalar alpha tail
    movq %r14, %rax
    andq $3, %rax
    jz .L1_alpha_tail_done
    movq %r14, %rcx
    subq %rax, %rcx
.L1_alpha_tail:
    cmpq %r14, %rcx
    jge .L1_alpha_tail_done
    leaq (%r9,%rbp,8), %rdi
    vmovsd (%rdi,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rcx,8)
    incq %rcx
    jmp .L1_alpha_tail
.L1_alpha_tail_done:

    incq %r8
    jmp .L1_i
.L1_end:

    # ---------------- Phase 2: D = beta*D + tmp*C ----------------
    # r12 already holds D, r9 holds tmp, r11 holds C, 
    # r13=ni, r14=nj, rbx=nl

    xorq %r8, %r8         # i = 0
.L2_i:
    cmpq %r13, %r8
    jge .L2_end

    # i*nl (element) for D and C
    movq %r8, %rax
    imulq %rbx, %rax
    movq %rax, %rbp       # i*nl

    # i*nj (element) for tmp
    movq %r8, %rax
    imulq %r14, %rax
    movq %rax, %rdi       # i*nj

    # j vector loop (4 doubles)
    xorq %rcx, %rcx       # j = 0
.L2_j_vec:
    cmpq %rbx, %rcx
    jge .L2_j_vec_done

    # accumulator = beta * D[i][j]
    leaq (%r12,%rbp,8), %rsi   # D row
    vmovupd (%rsi,%rcx,8), %ymm0
    movsd 8(%rsp), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm1, %ymm0, %ymm0

    # k loop (0..nj-1)
    xorq %rdx, %rdx       # k = 0
.L2_k:
    cmpq %r14, %rdx
    jge .L2_k_done

    # tmp_val = tmp[i][k]
    leaq (%r9,%rdi,8), %rax   # tmp row
    vmovsd (%rax,%rdx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C[k][j]
    movq %rdx, %rax
    imulq %rbx, %rax
    leaq (%r11,%rax,8), %rsi
    vmovupd (%rsi,%rcx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm0, %ymm3, %ymm0

    incq %rdx
    jmp .L2_k
.L2_k_done:

    # store accumulator back to D
    leaq (%r12,%rbp,8), %rsi
    vmovupd %ymm0, (%rsi,%rcx,8)

    addq $4, %rcx
    jmp .L2_j_vec
.L2_j_vec_done:

    # scalar tail for nl % 4
    movq %rbx, %rax
    andq $3, %rax
    jz .L2_tail_done
    movq %rbx, %rcx
    subq %rax, %rcx

.L2_tail:
    cmpq %rbx, %rcx
    jge .L2_tail_done

    # scalar: acc = beta * D[i][col]
    leaq (%r12,%rbp,8), %rsi
    vmovsd (%rsi,%rcx,8), %xmm0
    movsd 8(%rsp), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0

    # sum over k: tmp[i][k] * C[k][col]
    leaq (%r9,%rdi,8), %rax   # tmp row
    xorq %rdx, %rdx
.L2_tail_k:
    cmpq %r14, %rdx
    jge .L2_tail_k_done
    vmovsd (%rax,%rdx,8), %xmm2
    movq %rdx, %rsi
    imulq %rbx, %rsi
    leaq (%r11,%rsi,8), %rsi
    vmovsd (%rsi,%rcx,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    incq %rdx
    jmp .L2_tail_k
.L2_tail_k_done:

    # store acc to D[i][col]
    leaq (%r12,%rbp,8), %rsi
    vmovsd %xmm0, (%rsi,%rcx,8)

    incq %rcx
    jmp .L2_tail
.L2_tail_done:

    incq %r8
    jmp .L2_i
.L2_end:

    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
