.text
.globl mm2
.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V calling convention:
#   ni  -> %rdi
#   nj  -> %rsi
#   nk  -> %rdx
#   nl  -> %rcx
#   alpha -> %xmm0
#   beta  -> %xmm1
#   tmp -> %r8
#   A   -> %r9
#   B   -> [rsp+8]   (7th arg)
#   C   -> [rsp+16]  (8th arg)
#   D   -> [rsp+24]  (9th arg)

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    subq    $32, %rsp

    # Save arguments to registers
    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = nl

    # Pointers from stack (after 7 pushes = 56 bytes, plus 32 = 88 from original rsp)
    # Original rsp at entry points to return address.
    # After 7 pushes: rsp_orig - 56
    # After subq 32:  rsp_orig - 88
    # So [rsp_orig + 8]  = [rsp + 96]   -> B
    #    [rsp_orig + 16] = [rsp + 104]  -> C
    #    [rsp_orig + 24] = [rsp + 112]  -> D
    movq    96(%rsp),  %r11   # r11 = B
    movq    104(%rsp), %rbx   # rbx = C
    movq    112(%rsp), %r10   # r10 = D

    # r8 = tmp, r9 = A
    # alpha in xmm0, beta in xmm1
    # Save alpha and beta to stack
    movsd   %xmm0, -8(%rsp)    # -8(%rsp) = alpha
    movsd   %xmm1, -16(%rsp)   # -16(%rsp) = beta

    # Strides (in elements, we'll multiply by 8 where needed)
    # A: ni x nk, row stride = nk
    # B: nk x nj, row stride = nj
    # C: nj x nl, row stride = nl
    # D: ni x nl, row stride = nl
    # tmp: ni x nj, row stride = nj

    # Outer loop: i = 0 to ni-1
    xorl    %eax, %eax          # i = 0
.Louter:
    cmpq    %r12, %rax
    jge     .Ldone

    movq    %rax, %rcx          # rcx = i

    # A_i = A + i * nk * 8
    movq    %r14, %rdx
    imulq   %rcx, %rdx
    leaq    (%r9, %rdx, 8), %rdx   # rdx = &A[i][0]

    # tmp_i = tmp + i * nj * 8
    movq    %r13, %rdi
    imulq   %rcx, %rdi
    leaq    (%r8, %rdi, 8), %rdi   # rdi = &tmp[i][0]

    # D_i = D + i * nl * 8
    movq    %r15, %rsi
    imulq   %rcx, %rsi
    leaq    (%r10, %rsi, 8), %rsi  # rsi = &D[i][0]

    # --- Part 1: Zero tmp[i, :] ---
    movq    %r13, %rcx
    movsd   %xmm0, %xmm0        # zero
    shrd    $64, %xmm0, %xmm0   # ensure zero (already zero)
    # Actually just use xorps
    xorps   %xmm0, %xmm0
    leaq    (%rdi, %rcx, 8), %r11   # r11 = end of tmp row
.Lzero:
    cmpq    %r11, %rdi
    jge     .Lzero_done
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    jmp     .Lzero
.Lzero_done:

    # Recompute tmp_i since rdi was modified
    movq    %r13, %rdi
    imulq   %rcx, %rdi
    leaq    (%r8, %rdi, 8), %rdi   # rdi = &tmp[i][0]

    # --- k loop: accumulate alpha * A[i,k] * B[k,:] into tmp[i,:] ---
    xorl    %esi, %esi
.Lk:
    cmpq    %r14, %rsi
    jge     .Lk_done

    # a_val = alpha * A[i, k]
    movq    %r14, %rdx
    imulq   %rsi, %rdx
    leaq    (%rdx, %rax, 8), %rdx   # wait, need A[i,k] = A + (i*nk + k)*8
    # Let me recompute: A_i was computed as &A[i][0]. A[i,k] = A_i + k*8
    # rdx = &A[i][0]
    # So A[i,k] is at rdx + k*8
    movq    %rsi, %rdx
    shll    $3, %edx              # k * 8
    leaq    (%r9, %r14, 8), %rdx  # this is wrong, let me use the precomputed A_i
    # Actually I destroyed rdx. Let me restructure.

    # Let me use a cleaner approach:
    # Precompute base pointers once per i iteration.

.Lk_done:
    # This structure is getting complex. Let me rewrite more carefully.

.Louter_done:
    addq    $1, %rax
    jmp     .Louter

.Ldone:
    addq    $32, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
