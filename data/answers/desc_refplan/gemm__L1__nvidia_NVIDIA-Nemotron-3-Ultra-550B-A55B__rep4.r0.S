.text
.globl gemm
.type gemm, @function
gemm:
    pushq   %rbx                    # save callee-saved rbx

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk
    # rcx = C, r8 = A, r9 = B
    # xmm0 = alpha, xmm1 = beta

    movq    %rsi, %rbx              # rbx = nj
    andq    $-4, %rbx               # rbx = nj & -4 (end of vector part)
    vbroadcastsd %xmm1, %ymm5       # ymm5 = beta broadcast to 4 lanes

.Lrow_loop:
    # Scale current row of C by beta
    xorq    %rax, %rax              # j = 0

.Lvector_scale:
    cmpq    %rbx, %rax
    jae     .Lscalar_scale
    vmovupd (%rcx,%rax,8), %ymm3    # load 4 doubles from C
    vmulpd  %ymm5, %ymm3, %ymm3     # multiply by beta
    vmovupd %ymm3, (%rcx,%rax,8)    # store back
    addq    $4, %rax
    jmp     .Lvector_scale

.Lscalar_scale:
    cmpq    %rsi, %rax
    jae     .Lscale_done
    movsd   (%rcx,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2            # multiply by beta (scalar)
    movsd   %xmm2, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscalar_scale

.Lscale_done:
    # Inner loop over k
    xorq    %r11, %r11              # k = 0
    movq    %r9, %r10               # r10 = B (base pointer)

.Lk_loop:
    cmpq    %rdx, %r11              # compare k with nk
    jae     .Lk_loop_done

    # Load A[i][k], compute s = alpha * A[i][k], broadcast to ymm2
    movsd   (%r8,%r11,8), %xmm2
    mulsd   %xmm0, %xmm2            # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2       # ymm2 = broadcast(s)

    xorq    %rax, %rax              # j = 0

.Lvector_k:
    cmpq    %rbx, %rax
    jae     .Lscalar_k
    vmovupd (%r10,%rax,8), %ymm3    # load B[k][j:j+4]
    vmulpd  %ymm2, %ymm3, %ymm3     # ymm3 = s * B[k][j:j+4]
    vmovupd (%rcx,%rax,8), %ymm4    # load C[i][j:j+4]
    vaddpd  %ymm3, %ymm4, %ymm4     # C += s*B
    vmovupd %ymm4, (%rcx,%rax,8)    # store
    addq    $4, %rax
    jmp     .Lvector_k

.Lscalar_k:
    cmpq    %rsi, %rax
    jae     .Lscalar_k_done
    movsd   (%r10,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3            # xmm3 = s * B[k][j]
    addsd   (%rcx,%rax,8), %xmm3    # += C[i][j]
    movsd   %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscalar_k

.Lscalar_k_done:
    incq    %r11                    # k++
    leaq    (%r10,%rsi,8), %r10     # r10 += 8*nj (next row of B)
    jmp     .Lk_loop

.Lk_loop_done:
    # Advance to next row of C and A
    leaq    (%rcx,%rsi,8), %rcx     # C row += 8*nj
    leaq    (%r8,%rdx,8), %r8       # A row += 8*nk
    decq    %rdi                    # ni--
    jnz     .Lrow_loop

    popq    %rbx
    vzeroupper
    ret
