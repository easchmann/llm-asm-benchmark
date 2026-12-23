.text
.globl atax
.type atax, @function
atax:
    // rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    // Compute n_rounded = n & -4 (multiple of 4)
    mov     %rsi, %r11
    and     $-4, %r11                 // r11 = n_rounded

    // Clear y array (y is output only, initial contents undefined)
    vxorpd  %ymm0, %ymm0, %ymm0       // ymm0 = 0
    xor     %r10, %r10                // j = 0
.L_clear_y_vec:
    cmp     %r11, %r10
    jge     .L_clear_y_scalar
    vmovupd %ymm0, (%r8, %r10, 8)     // store 4 zeros
    add     $4, %r10
    jmp     .L_clear_y_vec
.L_clear_y_scalar:
    cmp     %rsi, %r10
    jge     .L_clear_y_done
    vmovsd  %xmm0, (%r8, %r10, 8)     // store 1 zero
    add     $1, %r10
    jmp     .L_clear_y_scalar
.L_clear_y_done:

    // Row loop: for i = 0 .. m-1
    test    %rdi, %rdi
    jz      .L_end                    // m >= 1 per spec, but safe
.L_row_loop:
    // Dot product: tmp[i] = sum_j A[i][j] * x[j]
    vxorpd  %ymm1, %ymm1, %ymm1       // ymm1 = 0 (4 partial sums)
    xor     %r10, %r10                // j = 0
.L_dot_vec:
    cmp     %r11, %r10
    jge     .L_dot_hadd
    vmovupd (%rdx, %r10, 8), %ymm2    // load A[i][j..j+3]
    vmovupd (%rcx, %r10, 8), %ymm3    // load x[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2       // ymm2 = A * x
    vaddpd  %ymm2, %ymm1, %ymm1       // accumulate
    add     $4, %r10
    jmp     .L_dot_vec
.L_dot_hadd:
    // Horizontal sum of 4 lanes in ymm1 -> scalar in xmm1
    vextractf128 $1, %ymm1, %xmm2     // xmm2 = high 128 bits
    vaddpd  %xmm2, %xmm1, %xmm1       // xmm1 = [a0+a2, a1+a3]
    vhaddpd %xmm1, %xmm1, %xmm1       // xmm1[0] = sum of all 4

    // Scalar tail for j = n_rounded .. n-1
.L_dot_scalar:
    cmp     %rsi, %r10
    jge     .L_dot_store
    vmovsd  (%rdx, %r10, 8), %xmm2    // A[i][j]
    vmovsd  (%rcx, %r10, 8), %xmm3    // x[j]
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    add     $1, %r10
    jmp     .L_dot_scalar
.L_dot_store:
    vmovsd  %xmm1, (%r9)              // tmp[i] = dot product

    // Update y: y[j] += A[i][j] * tmp[i]
    vbroadcastsd (%r9), %ymm4         // ymm4 = [tmp[i], tmp[i], tmp[i], tmp[i]]
    xor     %r10, %r10                // j = 0
.L_update_y_vec:
    cmp     %r11, %r10
    jge     .L_update_y_scalar
    vmovupd (%rdx, %r10, 8), %ymm2    // load A[i][j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm2       // ymm2 = A * tmp[i]
    vmovupd (%r8, %r10, 8), %ymm3     // load y[j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3       // y += A * tmp[i]
    vmovupd %ymm3, (%r8, %r10, 8)     // store y[j..j+3]
    add     $4, %r10
    jmp     .L_update_y_vec
.L_update_y_scalar:
    cmp     %rsi, %r10
    jge     .L_update_y_done
    vmovsd  (%rdx, %r10, 8), %xmm2    // A[i][j]
    vmulsd  %xmm4, %xmm2, %xmm2       // A * tmp[i] (xmm4 low lane = tmp[i])
    vaddsd  (%r8, %r10, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8, %r10, 8)     // y[j] += ...
    add     $1, %r10
    jmp     .L_update_y_scalar
.L_update_y_done:

    // Advance to next row
    lea     (%rdx, %rsi, 8), %rdx     // rdx += n * 8 (next row)
    add     $8, %r9                   // tmp++
    dec     %rdi
    jnz     .L_row_loop

.L_end:
    vzeroupper
    ret

.size atax, .-atax
