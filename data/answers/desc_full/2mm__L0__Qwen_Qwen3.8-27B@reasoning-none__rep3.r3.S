	.text
	.globl mm2
	.type mm2, @function

# mm2(long ni, long nj, long nk, long nl,
#       double alpha, double beta,
#       double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V AMD64 ABI argument mapping:
#   int/ptr args: rdi, rsi, rdx, rcx, r8, r9, then stack
#   float args:   xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
#
# Function args:
#   1: long ni       -> rdi
#   2: long nj       -> rsi
#   3: long nk       -> rdx
#   4: long nl       -> rcx
#   5: double alpha  -> xmm0
#   6: double beta   -> xmm1
#   7: double *tmp   -> r8
#   8: const double *A -> r9
#   9: const double *B -> [rsp+8]   (before any pushes)
#  10: const double *C -> [rsp+16]
#  11: double *D     -> [rsp+24]

mm2:
    # Save rbp and set up frame
    pushq   %rbp
    movq    %rsp, %rbp

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # The stack pointer has moved by 6*8 = 48 bytes plus the initial 8 for rbp = 56 bytes total
    # But since we use rbp, let's access args relative to rbp
    # After push rbp, rbp points to the saved rbp
    # The original [rsp+8] is now at [rbp+8]
    # The original [rsp+16] is now at [rbp+16]
    # The original [rsp+24] is now at [rbp+24]
    movq    8(%rbp), %r12   # B
    movq    16(%rbp), %r13  # C
    movq    24(%rbp), %r14  # D

    # Register plan:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl (saved in r15)
    # r8 = tmp, r9 = A, r12 = B, r13 = C, r14 = D
    # rbx = i, r10 = j, rcx = k, r11 = scratch
    # xmm0 = alpha, xmm1 = beta, xmm2 = accumulator, xmm3 = temp
    # r15 = nl

    movq    %rcx, %r15      # r15 = nl

    # ==================== PART 1: tmp = alpha * A * B ====================
    xorl    %ebx, %ebx       # i = 0

.Lp1_i:
    cmpq    %rdi, %rbx
    jge     .Lp1_done

    xorl    %r10d, %r10d     # j = 0

.Lp1_j:
    cmpq    %rsi, %r10
    jge     .Lp1_j_done

    # Compute &tmp[i*nj + j]
    # rax = i * nj + j
    movq    %rbx, %rax
    imulq   %rsi, %rax       # rax = i * nj
    addq    %r10, %rax       # rax = i*nj + j
    imulq   $8, %rax         # byte offset
    addq    %r8, %rax        # rax = &tmp[i*nj+j]
    movq    %rax, %r11       # r11 = tmp_addr

    # Initialize accumulator
    pxor    %xmm2, %xmm2

    # k loop
    xorl    %ecx, %ecx

.Lp1_k:
    cmpq    %rdx, %rcx
    jge     .Lp1_k_done

    # A[i*nk + k]
    movq    %rbx, %rax
    imulq   %rdx, %rax       # rax = i * nk
    addq    %rcx, %rax       # rax = i*nk + k
    imulq   $8, %rax
    addq    %r9, %rax        # rax = &A[i*nk+k]
    movsd   (%rax), %xmm3    # xmm3 = A[i*nk+k]

    # B[k*nj + j]
    movq    %rcx, %rax
    imulq   %rsi, %rax       # rax = k * nj
    addq    %r10, %rax       # rax = k*nj + j
    imulq   $8, %rax
    addq    %r12, %rax       # rax = &B[k*nj+j]
    mulsd   (%rax), %xmm3    # xmm3 = A[i*nk+k] * B[k*nj+j]

    # acc += alpha * product
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rcx
    jmp     .Lp1_k

.Lp1_k_done:
    movsd   %xmm2, (%r11)

    incq    %r10
    jmp     .Lp1_j

.Lp1_j_done:
    incq    %rbx
    jmp     .Lp1_i

.Lp1_done:

    # ==================== PART 2: D = beta * D + tmp * C ====================
    xorl    %ebx, %ebx         # i = 0

.Lp2_i:
    cmpq    %rdi, %rbx
    jge     .Lp2_done

    xorl    %r10d, %r10d       # j = 0

.Lp2_j:
    cmpq    %r15, %r10
    jge     .Lp2_j_done

    # Compute &D[i*nl + j]
    movq    %rbx, %rax
    imulq   %r15, %rax         # rax = i * nl
    addq    %r10, %rax         # rax = i*nl + j
    imulq   $8, %rax
    addq    %r14, %rax         # rax = &D[i*nl+j]
    movq    %rax, %r11         # r11 = D_addr

    # Load D and multiply by beta
    movsd   (%r11), %xmm2
    mulsd   %xmm1, %xmm2

    # k loop: k = 0 to nj-1
    xorl    %ecx, %ecx

.Lp2_k:
    cmpq    %rsi, %rcx
    jge     .Lp2_k_done

    # tmp[i*nj + k]
    movq    %rbx, %rax
    imulq   %rsi, %rax         # rax = i * nj
    addq    %rcx, %rax         # rax = i*nj + k
    imulq   $8, %rax
    addq    %r8, %rax
    movsd   (%rax), %xmm3      # xmm3 = tmp[i*nj+k]

    # C[k*nl + j]
    movq    %rcx, %rax
    imulq   %r15, %rax         # rax = k * nl
    addq    %r10, %rax         # rax = k*nl + j
    imulq   $8, %rax
    addq    %r13, %rax
    mulsd   (%rax), %xmm3      # xmm3 = tmp[i*nj+k] * C[k*nl+j]

    addsd   %xmm3, %xmm2

    incq    %rcx
    jmp     .Lp2_k

.Lp2_k_done:
    movsd   %xmm2, (%r11)

    incq    %r10
    jmp     .Lp2_j

.Lp2_j_done:
    incq    %rbx
    jmp     .Lp2_i

.Lp2_done:

    # Epilogue
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
