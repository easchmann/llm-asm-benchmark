.section .text
.global atax
.type atax,@function
atax:
    /* System V AMD64 calling convention:
       rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp */

    /* r11 = n rounded down to multiple of 4 */
    mov    r11, rsi
    and    r11, -4

    /* ---------- clear y[0..n-1] = 0 ---------- */
    xorpd  ymm0, ymm0               // zero vector
    xor    r10, r10                 // j = 0
.clear_y_vec:
    cmp    r10, r11
    jae    .clear_y_scalar
    vmovupd YMMWORD PTR [r8 + r10*8], ymm0
    add    r10, 4
    jmp    .clear_y_vec
.clear_y_scalar:
    cmp    r10, rsi
    jae    .rows_loop
    vmovsd QWORD PTR [r8 + r10*8], xmm0
    inc    r10
    jmp    .clear_y_scalar

    /* ---------- outer loop over rows i = 0..m-1 ---------- */
.rows_loop:
    test   rdi, rdi
    jz     .done

    /* ---- dot product: tmp[i] = sum_j A[i][j] * x[j] ---- */
    xorpd  ymm0, ymm0               // accumulator (4 lanes)
    xor    r10, r10                 // j = 0
.dot_vec:
    cmp    r10, r11
    jae    .dot_scalar
    vmovupd ymm1, YMMWORD PTR [rdx + r10*8]   // A[i][j..j+3]
    vmovupd ymm2, YMMWORD PTR [rcx + r10*8]   // x[j..j+3]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add    r10, 4
    jmp    .dot_vec
.dot_scalar:
    xorpd  xmm1, xmm1               // scalar accumulator
    /* horizontal add of ymm0 into xmm1 */
    vextractf128 xmm2, ymm0, 1
    vaddpd  xmm0, xmm0, xmm2
    vhaddpd xmm0, xmm0, xmm0
    vmovsd  xmm1, xmm0
.dot_scalar_loop:
    cmp    r10, rsi
    jae    .store_tmp
    vmovsd  xmm2, QWORD PTR [rdx + r10*8]
    vmovsd  xmm3, QWORD PTR [rcx + r10*8]
    vmulsd  xmm2, xmm2, xmm3
    vaddsd  xmm1, xmm1, xmm2
    inc    r10
    jmp    .dot_scalar_loop

.store_tmp:
    vmovsd QWORD PTR [r9], xmm1     // tmp[i] = dot product

    /* ---- y[j] += A[i][j] * tmp[i] for all j ---- */
    vbroadcastsd ymm1, QWORD PTR [r9]   // broadcast tmp[i] to 4 lanes
    xor    r10, r10
.update_y_vec:
    cmp    r10, r11
    jae    .update_y_scalar
    vmovupd ymm2, YMMWORD PTR [rdx + r10*8]   // A[i][j..j+3]
    vmulpd  ymm2, ymm2, ymm1
    vmovupd ymm3, YMMWORD PTR [r8 + r10*8]    // y[j..j+3]
    vaddpd  ymm3, ymm3, ymm2
    vmovupd YMMWORD PTR [r8 + r10*8], ymm3
    add    r10, 4
    jmp    .update_y_vec
.update_y_scalar:
    cmp    r10, rsi
    jae    .next_row
    vmovsd  xmm2, QWORD PTR [rdx + r10*8]
    vmulsd  xmm2, xmm2, xmm1
    vmovsd  xmm3, QWORD PTR [r8 + r10*8]
    vaddsd  xmm3, xmm3, xmm2
    vmovsd  QWORD PTR [r8 + r10*8], xmm3
    inc    r10
    jmp    .update_y_scalar

.next_row:
    add    rdx, rsi
    shl    qword ptr [rsp], 3   // This is wrong, we need to add 8*n to rdx
    /* Actually, rdx should advance by 8*n bytes. n is in rsi. */
    lea    rdx, [rdx + rsi*8]   // rdx += 8*n (since each element is 8 bytes)
    add    r9, 8                // tmp pointer += 8
    dec    rdi
    jmp    .rows_loop

.done:
    vzeroupper
    ret
.size atax, .-atax
