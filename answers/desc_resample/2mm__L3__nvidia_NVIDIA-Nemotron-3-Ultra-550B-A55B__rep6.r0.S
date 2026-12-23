.text
.globl mm2
.type mm2, @function
mm2:
    // Prologue: save callee-saved registers
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    // Load stack arguments (B, C, D) - after 6 pushes, original stack args are at rsp+56, rsp+64, rsp+72
    mov r14, [rsp + 56]   // B
    mov r15, [rsp + 64]   // C
    mov rbp, [rsp + 72]   // D

    // Move register arguments to callee-saved registers
    mov r12, r9           // A
    mov r13, r8           // tmp

    // Save sizes
    mov rbx, rdi          // ni
    mov r8,  rsi          // nj
    mov r9,  rdx          // nk
    mov r10, rcx          // nl

    // Broadcast alpha and beta to YMM registers (ymm4, ymm5)
    vbroadcastsd ymm4, xmm0   // alpha
    vbroadcastsd ymm5, xmm1   // beta

    // ------------------------------------------------------------------
    // Zero tmp (ni * nj elements)
    // ------------------------------------------------------------------
    mov r11, rbx
    imul r11, r8              // r11 = ni * nj
    xor rdi, rdi              // element index
    vxorpd ymm0, ymm0, ymm0
    mov rcx, r11
    shr rcx, 2                // vector count
    test rcx, rcx
    jz .zero_scalar
.zero_vec_loop:
    vmovupd [r13 + rdi*8], ymm0
    add rdi, 4
    dec rcx
    jnz .zero_vec_loop
.zero_scalar:
    and r11, 3
    test r11, r11
    jz .zero_done
.zero_scalar_loop:
    mov qword [r13 + rdi*8], 0
    inc rdi
    dec r11
    jnz .zero_scalar_loop
.zero_done:

    // ------------------------------------------------------------------
    // First multiplication: tmp = A * B   (tmp is ni x nj, A is ni x nk, B is nk x nj)
    // Loop structure:
    //   for i = 0..ni-1
    //     tmp_row = tmp + i*nj
    //     A_row   = A   + i*nk
    //     for k = 0..nk-1
    //       a = A_row[k]
    //       B_row = B + k*nj
    //       for j = 0..nj-1 (vectorized by 4)
    //         tmp_row[j] += a * B_row[j]
    // ------------------------------------------------------------------

    // r12 = A_row (starts at A base)
    // r13 = tmp_row (starts at tmp base)
    // r14 = B base
    // rbx = i counter (ni)
    // r8  = nj
    // r9  = nk

    // Use rbx as i counter (count down)
    // We'll keep nk in r9, nj in r8.
    // For k loop, use rsi as counter (count down from nk).
    // For j loop, use rcx for vector count, rdi for tmp_ptr, r11 for B_ptr.

    mov rbx, rbx          // ni (already)
    test rbx, rbx
    jz .scale_tmp         // if ni==0, skip

.i_loop:
    // r12 = A_row, r13 = tmp_row
    // k loop
    mov rsi, r9           // k counter = nk
    test rsi, rsi
    jz .next_i
.k_loop:
    // Load a = A_row[k] and broadcast
    vbroadcastsd ymm1, [r12 + rsi*8 - 8]   // since rsi counts down: k = rsi-1? Wait, we count down from nk to 1. So first k = nk-1. Address = A_row + (nk-1)*8 = r12 + rsi*8 - 8.
    // But easier: count up. Let's change to count up for simpler addressing.
    // We'll redo k loop with count up.

    // Actually, let's restructure k loop to count up from 0 to nk-1 using a separate register.
    // We'll use rsi as k index (0..nk-1). We'll keep nk in r9.
    // We'll do this after the i_loop label. But we already started writing count down. Let's restart the multiplication section with count up.

    // We'll jump to a new label .matmul_start and rewrite.

    jmp .matmul_start   // skip the current flawed loop

// We'll insert the correct multiplication code here.
.matmul_start:
    // Re-initialize pointers and counters
    // r12 = A base, r13 = tmp base, r14 = B base
    // rbx = ni, r8 = nj, r9 = nk
    // We'll use rdi for i index (0..ni-1)
    xor rdi, rdi
.i_loop2:
    // tmp_row = r13 + rdi * r8 * 8
    // A_row   = r12 + rdi * r9 * 8
    // Compute tmp_row and A_row using lea (since rdi changes each iteration, we can maintain running pointers)
    // But we can maintain running pointers in registers r11 (tmp_row) and rdx (A_row)
    // Let's do running pointers:
    // Before i_loop2, set r11 = r13 (tmp_row), rdx = r12 (A_row)
    // Then inside i_loop2, after processing, update r11 += r8*8, rdx += r9*8.

    // We'll do that. But we need to set them up before the loop.
    // Let's go back and write cleanly.

    // We'll scrap the above and write a clean version from .first_mul label.

    jmp .first_mul

// Clean implementation:
.first_mul:
    // Running pointers for rows
    mov r11, r13          // tmp_row = tmp base
    mov rdx, r12          // A_row   = A base
    // i counter
    xor rdi, rdi
.i_loop3:
    // k loop
    xor rsi, rsi
.k_loop3:
    // a = A_row[k]
    vbroadcastsd ymm1, [rdx + rsi*8]
    // B_row = B + rsi * nj * 8
    // We'll compute B_row pointer in rcx? But we need rcx for j loop. Let's use r10 for B_row? r10 holds nl, we can overwrite r10 temporarily? We need nl later. We'll save nl on stack or use another register.
    // We have r15 = C base, rbp = D base. We can use r10 for B_row since we don't need nl in this phase. We'll restore nl from r10 later? Actually r10 is nl, we can keep it in r10 and use a different register for B_row. We have rdi (i index), rsi (k index), rdx (A_row), r11 (tmp_row), r12 (A base), r13 (tmp base), r14 (B base), r15 (C base), rbp (D base), r8 (nj), r9 (nk). Free: rcx, r10, rdi? rdi is i index. We can use r10 for B_row.
    // Let's use r10 for B_row pointer.
    mov r10, r14
    // r10 = B + rsi * nj * 8. We can compute by adding rsi * nj * 8. Since rsi is k index, we can maintain B_row as running pointer inside k loop? But k loop is inside i, so for each i we reset B_row to B base. We can compute B_row = r14 + rsi * r8 * 8 using lea with scaled index? Not directly because scale is 8 and index is rsi, but we need to multiply by r8. We can do: lea r10, [r14 + rsi*8] then multiply? No.
    // Better: maintain B_row as running pointer: before k loop, set r10 = r14. Then each k iteration, add r8*8 to r10.
    // So we need to initialize r10 = r14 before k loop.
    // But we are inside k_loop3, so we need to set r10 before k_loop3.
    // Let's restructure: before k loop, set r10 = r14. Then inside k loop, use r10 as B_row, then add r8*8 to r10 for next k.
    // We'll do that.

    // We'll rewrite the loop structure with proper initialization.

    jmp .first_mul_clean

.first_mul_clean:
    // r11 = tmp_row (initially tmp base)
    // rdx = A_row   (initially A base)
    // r10 = B_row   (will be initialized per i)
    // rdi = i index
    xor rdi, rdi
.i_loop_clean:
    // Initialize B_row for this i
    mov r10, r14          // B_row = B base
    // k loop
    xor rsi, rsi
.k_loop_clean:
    // broadcast a = A_row[k]
    vbroadcastsd ymm1, [rdx + rsi*8]
    // j loop vectorized
    // tmp_ptr = r11, B_ptr = r10
    // We'll use rcx for vector count, r12? but r12 is A base. We can use r12 as tmp_ptr? No, we need A base later. We'll use r12 for tmp_ptr and r13 for B_ptr? But r13 is tmp base. We have r15, rbp, r8, r9. We can use r15 for tmp_ptr? But r15 is C base. We'll save C base on stack? Or we can use rcx and r11? We have r11 = tmp_row, we can use a copy for tmp_ptr. Let's use r12 for tmp_ptr and r13 for B_ptr? But r12 is A base, we need it for next i. We can keep A base in r12 and use another register for tmp_ptr. We have rdi (i index), rsi (k index), rdx (A_row), r10 (B_row), r11 (tmp_row). Free registers: rcx, r8, r9, r15, rbp. r8 and r9 are nj, nk. We can use rcx for vector count, and use r15 for tmp_ptr? But r15 is C base, we can overwrite it because we don't need C in first multiplication. We'll use r15 as tmp_ptr and rbp as B_ptr? But rbp is D base. We can use rbp as B_ptr. We'll save D base? We don't need D in first multiplication. So we can use r15 and rbp as temporary pointers.
    // Let's use:
    // r15 = tmp_ptr
    // rbp = B_ptr
    // rcx = vector count
    // Then after j loop, we restore r15 and rbp? But they are callee-saved, we must restore them at function end. We can overwrite them temporarily because we will restore them from the stack at the end (we pushed them). But we pushed r15 and rbp at the beginning. Their original values are on the stack. We can freely use r15 and rbp as temporaries and they will be restored when we pop. So it's safe.

    mov r15, r11          // tmp_ptr = tmp_row
    mov rbp, r10          // B_ptr = B_row
    mov rcx, r8           // nj
    shr rcx, 2            // vector count
    test rcx, rcx
    jz .scalar_j_clean
.vec_j_loop_clean:
    vmovupd ymm2, [rbp]           // load B
    vmovupd ymm3, [r15]           // load tmp
    vmulpd ymm2, ymm2, ymm1       // ymm2 = a * B
    vaddpd ymm3, ymm3, ymm2       // ymm3 = tmp + a*B
    vmovupd [r15], ymm3           // store tmp
    add r15, 32
    add rbp, 32
    dec rcx
    jnz .vec_j_loop_clean
.scalar_j_clean:
    // remainder = nj & 3
    mov rcx, r8
    and rcx, 3
    test rcx, rcx
    jz .next_k_clean
    // scalar a in xmm1 (low 64 bits of ymm1)
    vmovsd xmm1, xmm1         // just to ensure? Actually ymm1 has broadcast a, low 64 bits is a.
.scalar_j_loop_clean:
    vmovsd xmm2, [rbp]
    vmovsd xmm3, [r15]
    vmulsd xmm2, xmm2, xmm1
    vaddsd xmm3, xmm3, xmm2
    vmovsd [r15], xmm3
    add rbp, 8
    add r15, 8
    dec rcx
    jnz .scalar_j_loop_clean
.next_k_clean:
    // next k
    add r10, r8               // B_row += nj (in elements)
    lea r10, [r10*8]          // wait, r10 is in elements? We added r8 (which is nj in elements). But r10 was a pointer (bytes). We need to be consistent: either keep pointers in bytes or in elements.
    // We have been using byte pointers for memory operands: [rdx + rsi*8] etc. So r10 should be byte pointer.
    // In .vec_j_loop_clean we used [rbp] and added 32 (bytes). So rbp is byte pointer.
    // We initialized rbp = r10, and r10 was set to r14 (B base, byte pointer). Then we did add rbp, 32. So rbp is byte pointer.
    // For next k, we need to advance B_row by nj * 8 bytes.
    // So we should do: add r10, r8*8. But r8 is nj (elements). We can do: lea r10, [r10 + r8*8].
    // Let's fix: after .next_k_clean, we do: lea r10, [r10 + r8*8]
    // But we used r10 as B_row pointer (bytes). We added r8 (elements) incorrectly. Let's correct.

    // We'll restart the clean version with correct pointer arithmetic.

    jmp .first_mul_final

.first_mul_final:
    // All pointers in bytes.
    // r11 = tmp_row (bytes)
    // rdx = A_row (bytes)
    // r10 = B_row (bytes)
    // r14 = B base (bytes)
    // r8 = nj (elements)
    // r9 = nk (elements)
    // rdi = i index (0..ni-1)
    // rsi = k index (0..nk-1)

    // Initialize running row pointers
    mov r11, r13          // tmp_row = tmp base (bytes)
    mov rdx, r12          // A_row = A base (bytes)
    xor rdi, rdi
.i_loop_final:
    // Initialize B_row for this i
    mov r10, r14          // B_row = B base (bytes)
    xor rsi, rsi
.k_loop_final:
    // a = A_row[k]
    vbroadcastsd ymm1, [rdx + rsi*8]
    // j loop
    mov r15, r11          // tmp_ptr = tmp_row
    mov rbp, r10          // B_ptr = B_row
    mov rcx, r8
    shr rcx, 2
    test rcx, rcx
    jz .scalar_j_final
.vec_j_loop_final:
    vmovupd ymm2, [rbp]
    vmovupd ymm3, [r15]
    vmulpd ymm2, ymm2, ymm1
    vaddpd ymm3, ymm3, ymm2
    vmovupd [r15], ymm3
    add r15, 32
    add rbp, 32
    dec rcx
    jnz .vec_j_loop_final
.scalar_j_final:
    mov rcx, r8
    and rcx, 3
    test rcx, rcx
    jz .next_k_final
    vmovsd xmm1, xmm1     // ensure low 64 bits is a (already)
.scalar_j_loop_final:
    vmovsd xmm2, [rbp]
    vmovsd xmm3, [r15]
    vmulsd xmm2, xmm2, xmm1
    vaddsd xmm3, xmm3, xmm2
    vmovsd [r15], xmm3
    add rbp, 8
    add r15, 8
    dec rcx
    jnz .scalar_j_loop_final
.next_k_final:
    // Advance B_row by nj * 8 bytes
    lea r10, [r10 + r8*8]
    inc rsi
    cmp rsi, r9
    jne .k_loop_final
    // Advance tmp_row and A_row for next i
    lea r11, [r11 + r8*8]     // tmp_row += nj * 8
    lea rdx, [rdx + r9*8]     // A_row   += nk * 8
    inc rdi
    cmp rdi, rbx
    jne .i_loop_final

    // ------------------------------------------------------------------
    // Scale tmp by alpha (ymm4)
    // ------------------------------------------------------------------
.scale_tmp:
    // tmp has ni*nj elements at r13
    mov r11, rbx
    imul r11, r8          // total elements
    xor rdi, rdi
    mov rcx, r11
    shr rcx, 2
    test rcx, rcx
    jz .scale_tmp_scalar
.scale_tmp_vec:
    vmovupd ymm0, [r13 + rdi*8]
    vmulpd ymm0, ymm0, ymm4
    vmovupd [r13 + rdi*8], ymm0
    add rdi, 4
    dec rcx
    jnz .scale_tmp_vec
.scale_tmp_scalar:
    and r11, 3
    test r11, r11
    jz .scale_done
.scale_tmp_scalar_loop:
    vmovsd xmm0, [r13 + rdi*8]
    vmulsd xmm0, xmm0, xmm4   // xmm4 is low 64 bits of ymm4 (alpha)
    vmovsd [r13 + rdi*8], xmm0
    inc rdi
    dec r11
    jnz .scale_tmp_scalar_loop
.scale_done:

    // ------------------------------------------------------------------
    // Second multiplication: D = beta*D + tmp*C
    // First scale D by beta (ymm5)
    // ------------------------------------------------------------------
.scale_D:
    // D is ni x nl at rbp, total elements = ni * nl
    mov r11, rbx
    imul r11, r10         // ni * nl
    xor rdi, rdi
    mov rcx, r11
    shr rcx, 2
    test rcx, rcx
    jz .scale_D_scalar
.scale_D_vec:
    vmovupd ymm0, [rbp + rdi*8]
    vmulpd ymm0, ymm0, ymm5
    vmovupd [rbp + rdi*8], ymm0
    add rdi, 4
    dec rcx
    jnz .scale_D_vec
.scale_D_scalar:
    and r11, 3
    test r11, r11
    jz .scale_D_done
.scale_D_scalar_loop:
    vmovsd xmm0, [rbp + rdi*8]
    vmulsd xmm0, xmm0, xmm5
    vmovsd [rbp + rdi*8], xmm0
    inc rdi
    dec r11
    jnz .scale_D_scalar_loop
.scale_D_done:

    // ------------------------------------------------------------------
    // Accumulate tmp * C into D
    // tmp: ni x nj (r13), C: nj x nl (r15), D: ni x nl (rbp)
    // Loop:
    // for i = 0..ni-1
    //   D_row = D + i*nl
    //   for j = 0..nj-1
    //     t = tmp[i][j]
    //     C_row = C + j*nl
    //     for l = 0..nl-1 (vectorized)
    //       D_row[l] += t * C_row[l]
    // ------------------------------------------------------------------

    // We'll use running pointers for D_row and tmp_row.
    // r11 = D_row (bytes), initially rbp
    // rdx = tmp_row (bytes), initially r13
    // r8 = nj, r10 = nl
    // r15 = C base

    mov r11, rbp          // D_row = D base
    mov rdx, r13          // tmp_row = tmp base
    xor rdi, rdi          // i index
.i_loop2_final:
    // j loop
    xor rsi, rsi          // j index
.j_loop_final:
    // t = tmp_row[j]
    vbroadcastsd ymm1, [rdx + rsi*8]
    // C_row = C + j * nl * 8
    // We'll compute C_row pointer in rcx? We'll use a running pointer for C_row per j? Since j increments, we can maintain C_row = C base + j * nl * 8.
    // But we can compute C_row = r15 + rsi * r10 * 8 using lea? Not directly. We'll maintain C_row in a register, initialized to r15 at start of j loop? Actually for each j, C_row = C + j * nl * 8. We can compute it by starting at r15 and adding nl*8 each j iteration.
    // So before j loop, set r12 = r15 (C_row). Then each j, use r12 as C_row, then add r10*8.
    // But we need r12 for A base? We don't need A base anymore. We can use r12.
    // Let's do: before j loop, mov r12, r15. Then inside j loop, C_row = r12.
    // We'll also need D_row pointer for vector loop. D_row is r11 (constant for this i).
    // We'll use rbp for D_ptr? But rbp is D base, we can use a copy. We'll use r13 for D_ptr? But r13 is tmp base. We can use r14 for D_ptr? r14 is B base, not needed. We'll use r14 for D_ptr.
    // Let's allocate:
    // r12 = C_row (updated each j)
    // r14 = D_ptr (for vector loop)
    // rcx = vector count
    // r15 = C base (constant)
    // r11 = D_row (constant for this i)
    // rdx = tmp_row
    // rsi = j index

    // We'll restructure the j loop with these registers.

    jmp .accum_start

.accum_start:
    // We'll redo the accumulation loop with clear register allocation.
    // Registers at this point:
    // rbx = ni
    // r8  = nj
    // r10 = nl
    // r13 = tmp base
    // r15 = C base
    // rbp = D base
    // ymm4 = alpha (not needed), ymm5 = beta (not needed)
    // We'll use:
    // r11 = D_row (bytes)
    // rdx = tmp_row (bytes)
    // r12 = C_row (bytes)
    // r14 = D_ptr (bytes)
    // rdi = i index
    // rsi = j index
    // rcx = vector count

    mov r11, rbp          // D_row = D base
    mov rdx, r13          // tmp_row = tmp base
    xor rdi, rdi
.i_loop_accum:
    // Initialize C_row for this i
    mov r12, r15          // C_row = C base
    xor rsi, rsi
.j_loop_accum:
    // t = tmp_row[j]
    vbroadcastsd ymm1, [rdx + rsi*8]
    // Vector loop over l
    mov r14, r11          // D_ptr = D_row
    mov rcx, r10
    shr rcx, 2
    test rcx, rcx
    jz .scalar_l_accum
.vec_l_loop_accum:
    vmovupd ymm2, [r12]           // load C
    vmovupd ymm3, [r14]           // load D
    vmulpd ymm2, ymm2, ymm1       // t * C
    vaddpd ymm3, ymm3, ymm2       // D + t*C
    vmovupd [r14], ymm3           // store D
    add r12, 32
    add r14, 32
    dec rcx
    jnz .vec_l_loop_accum
.scalar_l_accum:
    mov rcx, r10
    and rcx, 3
    test rcx, rcx
    jz .next_j_accum
    vmovsd xmm1, xmm1
.scalar_l_loop_accum:
    vmovsd xmm2, [r12]
    vmovsd xmm3, [r14]
    vmulsd xmm2, xmm2, xmm1
    vaddsd xmm3, xmm3, xmm2
    vmovsd [r14], xmm3
    add r12, 8
    add r14, 8
    dec rcx
    jnz .scalar_l_loop_accum
.next_j_accum:
    // Advance C_row by nl * 8 bytes
    lea r12, [r12 + r10*8]
    inc rsi
    cmp rsi, r8
    jne .j_loop_accum
    // Advance D_row and tmp_row for next i
    lea r11, [r11 + r10*8]      // D_row += nl * 8
    lea rdx, [rdx + r8*8]       // tmp_row += nj * 8
    inc rdi
    cmp rdi, rbx
    jne .i_loop_accum

    // ------------------------------------------------------------------
    // Epilogue: restore callee-saved registers and return
    // ------------------------------------------------------------------
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

// We need to remove the earlier flawed loops and jumps. The above code has jumps to labels that are not defined in the final flow.
// We'll rewrite the entire function in a linear fashion without forward jumps to undefined labels.
// Let's produce the final linear code.

// We'll start over and write the complete function in a single linear block.
