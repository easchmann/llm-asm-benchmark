.section .text
.globl mm2
.type mm2, @function

mm2:
    // Prologue: save callee-saved registers and set up frame pointer
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // Load stack arguments (B, C, D)
    mov     16(%rbp), %r10          // B
    mov     24(%rbp), %r11          // C
    mov     32(%rbp), %r15          // D

    // Move size parameters to callee-saved registers
    mov     %rdi, %r14              // ni
    mov     %rsi, %r13              // nj
    mov     %rdx, %r12              // nk
    mov     %rcx, %rbx              // nl

    // Pointers already in registers:
    // %r8 = tmp, %r9 = A, %r10 = B, %r11 = C, %r15 = D
    // Broadcast alpha and beta to YMM registers
    vbroadcastsd    %xmm0, %ymm2    // alpha
    vbroadcastsd    %xmm1, %ymm3    // beta

    // ---------------------------------------------------------
    // Stage 1: tmp = alpha * A * B   (tmp is ni x nj)
    // ---------------------------------------------------------
    xor     %rdi, %rdi              // i = 0
.loop_i1:
    cmp     %rdi, %r14
    jge     .stage1_done

    // tmp_row = tmp + i * nj
    mov     %rdi, %rax
    imul    %r13, %rax
    add     %r8, %rax
    mov     %rax, %rsi              // %rsi = tmp_row

    // Zero tmp_row (size nj)
    vxorps  %ymm0, %ymm0, %ymm0     // zero vector
    xor     %rcx, %rcx              // j = 0
.zero_tmp:
    cmp     %rcx, %r13
    jge     .zero_tmp_done
    lea     4(%rcx), %rax
    cmp     %rax, %r13
    jg      .zero_tmp_scalar
    vmovupd %ymm0, (%rsi,%rcx,8)
    add     $4, %rcx
    jmp     .zero_tmp
.zero_tmp_scalar:
    movq    $0, (%rsi,%rcx,8)
    inc     %rcx
    cmp     %rcx, %r13
    jl      .zero_tmp_scalar
.zero_tmp_done:

    // Loop over k (0 .. nk-1)
    xor     %rdx, %rdx              // k = 0
.loop_k1:
    cmp     %rdx, %r12
    jge     .loop_k1_done

    // a = A[i*nk + k]
    mov     %rdi, %rax
    imul    %r12, %rax
    add     %rdx, %rax
    movsd   (%r9,%rax,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4     // a *= alpha (xmm0 holds alpha)
    vbroadcastsd %xmm4, %ymm4       // broadcast scaled a

    // Loop over j in steps of 4
    xor     %rcx, %rcx              // j = 0
.loop_j1:
    cmp     %rcx, %r13
    jge     .loop_j1_done
    lea     4(%rcx), %rax
    cmp     %rax, %r13
    jg      .loop_j1_scalar

    // Vector path (4 elements)
    // B[k*nj + j]
    mov     %rdx, %rax
    imul    %r13, %rax
    add     %rcx, %rax
    vmovupd (%r10,%rax,8), %ymm5    // load B values
    // tmp_row[j]
    vmovupd (%rsi,%rcx,8), %ymm6
    // FMA: tmp_row[j] += a_scaled * B
    vfmadd231pd %ymm4, %ymm5, %ymm6
    vmovupd %ymm6, (%rsi,%rcx,8)    // store back

    add     $4, %rcx
    jmp     .loop_j1

.loop_j1_scalar:
    // Scalar remainder (1-3 elements)
    mov     %rdx, %rax
    imul    %r13, %rax
    add     %rcx, %rax
    movsd   (%r10,%rax,8), %xmm5    // B value
    movsd   (%rsi,%rcx,8), %xmm6    // tmp value
    mulsd   %xmm4, %xmm5            // a_scaled * B
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%rsi,%rcx,8)
    inc     %rcx
    cmp     %rcx, %r13
    jl      .loop_j1_scalar
.loop_j1_done:

    inc     %rdx
    jmp     .loop_k1
.loop_k1_done:

    inc     %rdi
    jmp     .loop_i1
.stage1_done:

    // ---------------------------------------------------------
    // Stage 2: D = tmp * C + beta * D   (D is ni x nl)
    // ---------------------------------------------------------
    xor     %rdi, %rdi              // i = 0
.loop_i2:
    cmp     %rdi, %r14
    jge     .stage2_done

    // D_row = D + i * nl
    mov     %rdi, %rax
    imul    %rbx, %rax
    add     %r15, %rax
    mov     %rax, %rsi              // %rsi = D_row

    // tmp_row = tmp + i * nj
    mov     %rdi, %rax
    imul    %r13, %rax
    add     %r8, %rax
    mov     %rax, %rdx              // %rdx = tmp_row

    // Scale D_row by beta
    xor     %rcx, %rcx              // l = 0
.scale_D:
    cmp     %rcx, %rbx
    jge     .scale_D_done
    lea     4(%rcx), %rax
    cmp     %rax, %rbx
    jg      .scale_D_scalar
    vmovupd (%rsi,%rcx,8), %ymm6
    vmulpd  %ymm3, %ymm6, %ymm6     // multiply by beta
    vmovupd %ymm6, (%rsi,%rcx,8)
    add     $4, %rcx
    jmp     .scale_D
.scale_D_scalar:
    movsd   (%rsi,%rcx,8), %xmm6
    mulsd   %xmm1, %xmm6            // xmm1 holds beta
    movsd   %xmm6, (%rsi,%rcx,8)
    inc     %rcx
    cmp     %rcx, %rbx
    jl      .scale_D_scalar
.scale_D_done:

    // Accumulate tmp * C into D_row
    xor     %rcx, %rcx              // j = 0
.loop_j2:
    cmp     %rcx, %r13
    jge     .loop_j2_done

    // t = tmp_row[j]
    movsd   (%rdx,%rcx,8), %xmm7
    vbroadcastsd %xmm7, %ymm7       // broadcast t

    // Loop over l in steps of 4
    xor     %r8, %r8                // l = 0 (reuse r8 as index)
.loop_l2:
    cmp     %r8, %rbx
    jge     .loop_l2_done
    lea     4(%r8), %rax
    cmp     %rax, %rbx
    jg      .loop_l2_scalar

    // Vector path (4 elements)
    // C[j*nl + l]
    mov     %rcx, %rax
    imul    %rbx, %rax
    add     %r8, %rax
    vmovupd (%r11,%rax,8), %ymm8    // load C values
    // D_row[l]
    vmovupd (%rsi,%r8,8), %ymm9
    // FMA: D_row[l] += t * C
    vfmadd231pd %ymm7, %ymm8, %ymm9
    vmovupd %ymm9, (%rsi,%r8,8)     // store back

    add     $4, %r8
    jmp     .loop_l2

.loop_l2_scalar:
    // Scalar remainder (1-3 elements)
    mov     %rcx, %rax
    imul    %rbx, %rax
    add     %r8, %rax
    movsd   (%r11,%rax,8), %xmm8    // C value
    movsd   (%rsi,%r8,8), %xmm9     // D value
    mulsd   %xmm7, %xmm8            // t * C
    addsd   %xmm8, %xmm9
    movsd   %xmm9, (%rsi,%r8,8)
    inc     %r8
    cmp     %r8, %rbx
    jl      .loop_l2_scalar
.loop_l2_done:

    inc     %rcx
    jmp     .loop_j2
.loop_j2_done:

    inc     %rdi
    jmp     .loop_i2
.stage2_done:

    // Epilogue: restore callee-saved registers and return
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm2, .-mm2
