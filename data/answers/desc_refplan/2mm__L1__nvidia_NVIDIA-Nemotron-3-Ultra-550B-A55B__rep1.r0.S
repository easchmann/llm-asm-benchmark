.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Load stack arguments (B, C, D) after 6 pushes (48 bytes)
    mov     56(%rsp), %r10      # B
    mov     64(%rsp), %r11      # C
    mov     72(%rsp), %r12      # D

    # ---------------------------------------------------------
    # Phase 1: tmp = alpha * A * B
    # ---------------------------------------------------------
    mov     %r8, %r13           # r13 = tmp row pointer (starts at tmp base)
    mov     %r9, %r14           # r14 = A row pointer (starts at A base)
    mov     %rdi, %rbx          # rbx = ni (outer loop counter)
    mov     %rsi, %r9
    and     $-4, %r9            # r9 = nj & -4 (vector loop bound for j)

.Lphase1_outer:
    test    %rbx, %rbx
    jz      .Lphase1_done
    dec     %rbx

    # Zero the current tmp row (size nj)
    vxorpd  %ymm4, %ymm4, %ymm4     # ymm4 = 0
    xor     %rax, %rax              # j = 0
.Lzero_tmp_vec:
    cmp     %r9, %rax
    jge     .Lzero_tmp_scalar
    vmovupd %ymm4, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lzero_tmp_vec
.Lzero_tmp_scalar:
    cmp     %rsi, %rax
    jge     .Lzero_tmp_done
    vmovsd  %xmm4, (%r13,%rax,8)
    inc     %rax
    jmp     .Lzero_tmp_scalar
.Lzero_tmp_done:

    # Loop over k = 0 .. nk-1
    xor     %rbp, %rbp          # k = 0
    mov     %r10, %r15          # r15 = B row pointer (starts at B base)
.Lphase1_k_loop:
    cmp     %rdx, %rbp
    jge     .Lphase1_k_done

    # Load A[i][k], multiply by alpha, broadcast
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2     # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2       # ymm2 = broadcast(alpha * A[i][k])

    # Inner loop over j (vectorized by 4)
    xor     %rax, %rax
.Lphase1_j_vec:
    cmp     %r9, %rax
    jge     .Lphase1_j_scalar
    vmovupd (%r15,%rax,8), %ymm4    # load B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4     # multiply by broadcast scalar
    vmovupd (%r13,%rax,8), %ymm5    # load tmp[i][j..j+3]
    vaddpd  %ymm4, %ymm5, %ymm5     # accumulate
    vmovupd %ymm5, (%r13,%rax,8)    # store back
    add     $4, %rax
    jmp     .Lphase1_j_vec
.Lphase1_j_scalar:
    cmp     %rsi, %rax
    jge     .Lphase1_j_done
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r13,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    inc     %rax
    jmp     .Lphase1_j_scalar
.Lphase1_j_done:

    # Advance to next row of B (stride = 8*nj)
    lea     (%r15,%rsi,8), %r15
    inc     %rbp
    jmp     .Lphase1_k_loop
.Lphase1_k_done:

    # Advance tmp and A row pointers for next i
    lea     (%r13,%rsi,8), %r13     # tmp += 8*nj
    lea     (%r14,%rdx,8), %r14     # A   += 8*nk
    jmp     .Lphase1_outer
.Lphase1_done:

    # ---------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # ---------------------------------------------------------
    vbroadcastsd %xmm1, %ymm3       # ymm3 = broadcast(beta)
    mov     %r8, %r13               # r13 = tmp row pointer (reset to tmp base)
    mov     %r12, %r14              # r14 = D row pointer (starts at D base)
    mov     %rdi, %rbx              # rbx = ni (outer loop counter)
    mov     %rcx, %r9
    and     $-4, %r9                # r9 = nl & -4 (vector loop bound for l)

.Lphase2_outer:
    test    %rbx, %rbx
    jz      .Lphase2_done
    dec     %rbx

    # Scale current D row by beta
    xor     %rax, %rax
.Lphase2_scale_vec:
    cmp     %r9, %rax
    jge     .Lphase2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add     $4, %rax
    jmp     .Lphase2_scale_vec
.Lphase2_scale_scalar:
    cmp     %rcx, %rax
    jge     .Lphase2_scale_done
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    inc     %rax
    jmp     .Lphase2_scale_scalar
.Lphase2_scale_done:

    # Loop over j = 0 .. nj-1
    xor     %rbp, %rbp          # j = 0
    mov     %r11, %r15          # r15 = C row pointer (starts at C base)
.Lphase2_j_loop:
    cmp     %rsi, %rbp
    jge     .Lphase2_j_done

    # Load tmp[i][j] and broadcast
    vmovsd  (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Inner loop over l (vectorized by 4)
    xor     %rax, %rax
.Lphase2_l_vec:
    cmp     %r9, %rax
    jge     .Lphase2_l_scalar
    vmovupd (%r15,%rax,8), %ymm4    # load C[j][l..l+3]
    vmulpd  %ymm2, %ymm4, %ymm4     # multiply by broadcast tmp[i][j]
    vmovupd (%r14,%rax,8), %ymm5    # load D[i][l..l+3]
    vaddpd  %ymm4, %ymm5, %ymm5     # accumulate
    vmovupd %ymm5, (%r14,%rax,8)    # store back
    add     $4, %rax
    jmp     .Lphase2_l_vec
.Lphase2_l_scalar:
    cmp     %rcx, %rax
    jge     .Lphase2_l_done
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r14,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    inc     %rax
    jmp     .Lphase2_l_scalar
.Lphase2_l_done:

    # Advance to next row of C (stride = 8*nl)
    lea     (%r15,%rcx,8), %r15
    inc     %rbp
    jmp     .Lphase2_j_loop
.Lphase2_j_done:

    # Advance tmp and D row pointers for next i
    lea     (%r13,%rsi,8), %r13     # tmp += 8*nj
    lea     (%r14,%rcx,8), %r14     # D   += 8*nl
    jmp     .Lphase2_outer
.Lphase2_done:

    # Epilogue
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
.size mm2, .-mm2
