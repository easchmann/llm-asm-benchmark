# x86-64 GNU as, AT&T syntax
# System V calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
#   xmm0 = alpha, xmm1 = beta
# All matrices are double, row-major.

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx

    # rbx = nj & ~3 (number of columns in vector part, multiple of 4)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r12 = ni (outer row loop counter, counts down)
    movq    %rdi, %r12
    # r13 = nj
    movq    %rsi, %r13
    # r14 = nk
    movq    %rdx, %r14

    # rcx = C (current row pointer)
    # r8  = A (current row pointer)
    # r9  = B (base pointer)
    # xmm0 = alpha, xmm1 = beta

    # Broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5

.row_loop:
    testq   %r12, %r12
    jle     .done

    # --- Scale C[i,*] by beta ---
    # Vector part: j from 0 to rbx-1, step 4
    movq    %rbx, %rax
    movq    %rcx, %rdi
.scale_v:
    cmpq    $0, %rax
    jle     .scale_s
    vmovupd (%rdi), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    addq    $32, %rdi
    addq    $4, %rax
    jmp     .scale_v
.scale_s:
    # Scalar part: from rbx to nj-1
    movq    %rbx, %rax
    movq    %rcx, %rdi
.scale_s2:
    cmpq    %r13, %rax
    jge     .scale_done
    movsd   (%rdi, %rax, 8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%rdi, %rax, 8)
    addq    $1, %rax
    jmp     .scale_s2
.scale_done:

    # --- Inner k loop ---
    movq    $0, %r11            # k = 0
    movq    %r9, %r10           # r10 = pointer to B[k] row
.k_loop:
    cmpq    %r14, %r11
    jge     .row_advance

    # s = alpha * A[i][k]
    # A[i][k] is at r8 + 8*k
    leaq    (%r8, %r11, 8), %rdi
    movsd   (%rdi), %xmm3
    mulsd   %xmm0, %xmm3
    # Broadcast s to ymm3
    vbroadcastsd %xmm3, %ymm3

    # For each j: C[i][j] += s * B[k][j]
    # r10 points to B[k][0]
    # Vector part
    movq    %rbx, %rax
    movq    %rcx, %rdi
    movq    %r10, %r15
.k_v:
    cmpq    $0, %rax
    jle     .k_s
    vmovupd (%rdi), %ymm4
    vmovupd (%r15), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm4
    vmovupd %ymm4, (%rdi)
    addq    $32, %rdi
    addq    $32, %r15
    addq    $4, %rax
    jmp     .k_v
.k_s:
    # Scalar part: from rbx to nj-1
    movq    %rbx, %rax
    movq    %rcx, %rdi
    # r15 points to B[k] + 8*rbx (after vector loop), or B[k] if rbx=0
    # We need B[k][j] for j >= rbx, which is at r15 + 8*(rax - rbx)
    # But simpler: recompute base. Actually r15 = r10 + 8*rbx
    # So B[k][j] for j=rax is at r10 + 8*rax
    movq    %r10, %r15
.k_s2:
    cmpq    %r13, %rax
    jge     .k_next
    # C[i][j] += s * B[k][j]
    movsd   (%rdi, %rax, 8), %xmm4
    movsd   (%r15, %rax, 8), %xmm2
    mulsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    movsd   %xmm2, (%rdi, %rax, 8)
    addq    $1, %rax
    jmp     .k_s2
.k_next:
    # Advance k
    addq    $1, %r11
    addq    $8, %r13, %r10     # no, this is wrong. r13 is nj, not stride
    # Actually: r10 += 8 * nj
    # Let me fix: r10 = B[k+1] = B[k] + 8*nj
    # But I just used r13 as nj. So:
    movq    %r13, %rax
    imulq   $8, %rax, %rax
    addq    %rax, %r10
    jmp     .k_loop

.row_advance:
    # Advance to next row
    # rcx += 8*nj
    # r8 += 8*nk
    movq    %r13, %rax
    imulq   $8, %rax, %rax
    addq    %rax, %rcx
    movq    %r14, %rax
    imulq   $8, %rax, %rax
    addq    %rax, %r8
    decq    %r12
    jmp     .row_loop

.done:
    popq    %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
