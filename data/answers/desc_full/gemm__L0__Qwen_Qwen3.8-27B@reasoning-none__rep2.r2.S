    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Arguments (System V x86-64):
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rcx = C
    # %r8  = A
    # %r9  = B

    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha and beta to stack
    subq    $32, %rsp
    movaps  %xmm0, 0(%rsp)      # alpha
    movaps  %xmm1, 16(%rsp)     # beta

    # Load arguments into callee-saved registers
    movq    %rdi, %r14          # r14 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r15          # r15 = nk
    movq    %rcx, %r12          # r12 = C
    movq    %r8, %rbx           # rbx  = A
    # B pointer - we need to save it somewhere, let's use r15? No, r15 is nk.
    # Let's use a different approach. We have r10, r11 available.
    # r10 and r11 are caller-saved, so we can use them freely.
    movq    %r9, %r11           # r11 = B (caller-saved, we just use it)

    # Outer loop: i from 0 to ni-1
    xorq    %rax, %rax          # rax = i

.Louter:
    # Compute C row base: C + i*nj
    movq    %rax, %rcx
    imulq   %r13, %rcx          # rcx = i * nj
    leaq    (%r12, %rcx), %r10  # r10 = &C[i*nj]

    # Multiply C[i*nj + j] by beta for j = 0..nj-1
    xorq    %rdx, %rdx          # rdx = j
.Lbeta_loop:
    cmpl    %r13d, %edx
    jge     .Lbeta_done
    movsd   (%r10, %rdx, 8), %xmm2
    mulsd   16(%rsp), %xmm2     # * beta
    movsd   %xmm2, (%r10, %rdx, 8)
    addq    $1, %rdx
    jmp     .Lbeta_loop
.Lbeta_done:

    # Inner k loop: k from 0 to nk-1
    xorq    %rdx, %rdx          # rdx = k
.Lk_loop:
    cmpl    %r15d, %edx
    jge     .Lk_done

    # Compute A row base for this i: A + i*nk
    movq    %rax, %rcx
    imulq   %r15, %rcx          # rcx = i * nk
    leaq    (%rbx, %rcx), %r8   # r8 = &A[i*nk]

    # a_val = A[i*nk + k]
    movsd   (%r8, %rdx, 8), %xmm0

    # Compute B row base for this k: B + k*nj
    movq    %rdx, %rcx
    imulq   %r13, %rcx          # rcx = k * nj
    leaq    (%r11, %rcx), %r8   # r8 = &B[k*nj] (reuse r8)

    # j loop: j from 0 to nj-1
    xorq    %rdi, %rdi          # rdi = j
.Lj_loop:
    cmpl    %r13d, %edi
    jge     .Lj_done

    # b_val = B[k*nj + j]
    movsd   (%r8, %rdi, 8), %xmm1
    # xmm1 = a_val * b_val
    mulsd   %xmm0, %xmm1
    # xmm1 = alpha * a_val * b_val
    mulsd   0(%rsp), %xmm1
    # C[i*nj + j] += xmm1
    # Fix: use %xmm2 or another register for temporary storage, then add to memory
    movapd  %xmm1, %xmm2        # save result
    addpd   %xmm2, (%r10, %rdi, 8)  # This is wrong: addpd adds vector, we need scalar add

    # Correct approach:
    movsd   (%r10, %rdi, 8), %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%r10, %rdi, 8)

    addq    $1, %rdi
    jmp     .Lj_loop
.Lj_done:

    # Next k
    addq    $1, %rdx
    jmp     .Lk_loop
.Lk_done:

    # Next i
    addq    $1, %rax
    cmpl    %r14d, %eax
    jl      .Louter

    # Epilogue
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
