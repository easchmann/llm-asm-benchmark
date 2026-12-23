# void heat3d(long tsteps, long n, double *A, double *B)
#
# System V AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# Computes tsteps iterations of the 3D 7-point Jacobi stencil, alternating
# A -> B and B -> A, writing only interior points (1 <= i,j,k <= n-2).
# Boundary elements are left untouched. Uses SSE2/AVX scalar+2-wide ops
# along the contiguous k dimension.

.text
.globl heat3d
.type heat3d, @function

heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    testq   %rdi, %rdi
    jle     .Lheat_done
    cmpq    $3, %rsi
    jl      .Lheat_done

    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

.Lheat_tloop:
    movq    %r14, %rdi      # src = A
    movq    %r15, %rsi      # dst = B
    movq    %r13, %rdx      # n
    call    stencil_pass

    movq    %r15, %rdi      # src = B
    movq    %r14, %rsi      # dst = A
    movq    %r13, %rdx      # n
    call    stencil_pass

    decq    %r12
    jnz     .Lheat_tloop

.Lheat_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size heat3d, .-heat3d

# ----------------------------------------------------------------------
# stencil_pass(src=rdi, dst=rsi, n=rdx)
#
#   for i in [1, n-2], j in [1, n-2], k in [1, n-2]:
#     dst[i,j,k] = 0.125*(src[i+1,j,k] - 2*src[i,j,k] + src[i-1,j,k])
#                + 0.125*(src[i,j+1,k] - 2*src[i,j,k] + src[i,j-1,k])
#                + 0.125*(src[i,j,k+1] - 2*src[i,j,k] + src[i,j,k-1])
#                + src[i,j,k]
#
# Standard SysV calling convention; calls nothing else.
# ----------------------------------------------------------------------
.type stencil_pass, @function
stencil_pass:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $8, %rsp        # keep stack 16-byte aligned (6 pushes = even, +8 pad)

    # rdi = src, rsi = dst, rdx = n
    movq    %rdx, %rbx           # rbx = n
    leaq    -1(%rbx), %r12       # r12 = n-1 (exclusive upper bound for i/j/k)

    movq    %rbx, %r13
    imulq   %rbx, %r13           # r13 = n*n  (elements per i-step)
    movq    %r13, %rbp
    shlq    $3, %rbp              # rbp = i-stride in bytes = n*n*8

    movq    %rbx, %r14
    shlq    $3, %r14              # r14 = j-stride in bytes = n*8

    vmovsd  .Lhalf_const(%rip), %xmm8
    vmovddup %xmm8, %xmm8          # xmm8 = [0.125, 0.125]

    movq    $1, %r9               # r9 = i
.Lsp_i_loop:
    cmpq    %r12, %r9
    jge     .Lsp_i_done

    movq    $1, %r10              # r10 = j
.Lsp_j_loop:
    cmpq    %r12, %r10
    jge     .Lsp_j_done

    # base index (elements) of (i, j, 0) = (i*n + j)*n
    movq    %r9, %rax
    imulq   %rbx, %rax
    addq    %r10, %rax
    imulq   %rbx, %rax            # rax = (i*n+j)*n

    leaq    (%rdi, %rax, 8), %rcx     # rcx = &src[i,j,0]
    leaq    (%rsi, %rax, 8), %rdx     # rdx = &dst[i,j,0]  (n already consumed; safe to clobber)

    movq    $1, %r11              # r11 = k
.Lsp_k_loop:
    cmpq    %r12, %r11
    jge     .Lsp_k_done

    # check if 2 more k iterations fit (vector path) else scalar
    movq    %r12, %rax
    subq    %r11, %rax            # rax = remaining iterations (n-1-k)
    cmpq    $2, %rax
    jl      .Lsp_k_scalar

    leaq    (%rcx, %r11, 8), %rax      # &src[i,j,k]

    vmovupd (%rax), %xmm0               # center: [k, k+1]
    vmovupd (%rax, %rbp, 1), %xmm1      # i+1
    movq    %rax, %r8
    subq    %rbp, %r8
    vmovupd (%r8), %xmm2                # i-1
    vmovupd (%rax, %r14, 1), %xmm3      # j+1
    movq    %rax, %r8
    subq    %r14, %r8
    vmovupd (%r8), %xmm4                # j-1
    vmovupd 8(%rax), %xmm5              # k+1
    vmovupd -8(%rax), %xmm6             # k-1

    vsubpd  %xmm0, %xmm1, %xmm7         # (i+1)-c
    vsubpd  %xmm0, %xmm2, %xmm9         # (i-1)-c
    vaddpd  %xmm9, %xmm7, %xmm7

    vsubpd  %xmm0, %xmm3, %xmm9         # (j+1)-c
    vaddpd  %xmm9, %xmm7, %xmm7
    vsubpd  %xmm0, %xmm4, %xmm9         # (j-1)-c
    vaddpd  %xmm9, %xmm7, %xmm7

    vsubpd  %xmm0, %xmm5, %xmm9         # (k+1)-c
    vaddpd  %xmm9, %xmm7, %xmm7
    vsubpd  %xmm0, %xmm6, %xmm9         # (k-1)-c
    vaddpd  %xmm9, %xmm7, %xmm7

    vmulpd  %xmm8, %xmm7, %xmm7         # *0.125
    vaddpd  %xmm0, %xmm7, %xmm7         # + center

    leaq    (%rdx, %r11, 8), %rax
    vmovupd %xmm7, (%rax)

    addq    $2, %r11
    jmp     .Lsp_k_loop

.Lsp_k_scalar:
    leaq    (%rcx, %r11, 8), %rax

    vmovsd  (%rax), %xmm0
    vmovsd  (%rax, %rbp, 1), %xmm1
    movq    %rax, %r8
    subq    %rbp, %r8
    vmovsd  (%r8), %xmm2
    vmovsd  (%rax, %r14, 1), %xmm3
    movq    %rax, %r8
    subq    %r14, %r8
    vmovsd  (%r8), %xmm4
    vmovsd  8(%rax), %xmm5
    vmovsd  -8(%rax), %xmm6

    vsubsd  %xmm0, %xmm1, %xmm7
    vsubsd  %xmm0, %xmm2, %xmm9
    vaddsd  %xmm9, %xmm7, %xmm7
    vsubsd  %xmm0, %xmm3, %xmm9
    vaddsd  %xmm9, %xmm7, %xmm7
    vsubsd  %xmm0, %xmm4, %xmm9
    vaddsd  %xmm9, %xmm7, %xmm7
    vsubsd  %xmm0, %xmm5, %xmm9
    vaddsd  %xmm9, %xmm7, %xmm7
    vsubsd  %xmm0, %xmm6, %xmm9
    vaddsd  %xmm9, %xmm7, %xmm7

    vmulsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7

    leaq    (%rdx, %r11, 8), %rax
    vmovsd  %xmm7, (%rax)

    incq    %r11
    jmp     .Lsp_k_loop

.Lsp_k_done:
    incq    %r10
    jmp     .Lsp_j_loop

.Lsp_j_done:
    incq    %r9
    jmp     .Lsp_i_loop

.Lsp_i_done:
    add     $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size stencil_pass, .-stencil_pass

.section .rodata
.align 16
.Lhalf_const:
    .double 0.125
