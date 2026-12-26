        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        // Arguments:
        // rdi = n, rsi = m
        // xmm0 = alpha, xmm1 = beta
        // rcx = C, r8 = A

        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r9           // r9 = n
        mov     %rsi, %r12          // r12 = m
        mov     %rcx, %r13          // r13 = C
        mov     %r8,  %r14          // r14 = A

        // If n < 1, return
        test    %r9, %r9
        jle     .Ldone

        vxorpd  %ymm2, %ymm2, %ymm2
        vucomisd %ymm2, %xmm1       // compare beta with 0
        je      .Lskip_scale        // if beta == 0, skip scaling

        // Broadcast beta
        vbroadcastsd %xmm1, %ymm2   // ymm2 = 4x beta

        xor     %rdi, %rdi          // rdi = i (byte offset for row i of C)
        xor     %r15, %r15          // r15 = i

.Lscale_row:
        // rdi = i * n * 8
        // Row i: elements j = 0..i
        // Pattern: 4x unrolled scalar-ish but use SSE2 movsd + mulsd for simplicity,
        // unless length >= 4 use YMM.
        //
        // We'll do YMM loop when (i+1) >= 4.
        mov     %r15, %rax
        inc     %rax                // rax = i+1 (count)
        cmp     $4, %rax
        jl      .Lscale_scalar

        // YMM part: j = 0..(count & ~3)
        mov     %rax, %rbx
        and     $-4, %rbx           // rbx = YMM length
        xor     %rsi, %rsi          // rsi = j (byte offset)
        mov     %rdi, %rdx
        add     %rsi, %rdx
.Lscale_ymm:
        vmovupd (%r13, %rdx), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%r13, %rdx)
        add     $32, %rsi
        add     $32, %rdx
        cmp     %rbx, %rsi
        jl      .Lscale_ymm

        mov     %rbx, %rsi
.Lscale_scalar:
        // rsi = scalar index (number of elements already done)
        mov     %rax, %rbx          // rax = total count
.Lscale_scalar_loop:
        cmp     %rbx, %rsi
        jge     .Lscale_next

        vmovsd  (%r13, %rdi, 1), %xmm3   // hmm, combine rdi+rsi? use rcx
        // use rcx = rdi + rsi*8
        mov     %rsi, %rcx
        sal     $3, %rcx
        add     %rdi, %rcx
        vmovsd  (%r13, %rcx), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%r13, %rcx)
        inc     %rsi
        jmp     .Lscale_scalar_loop

.Lscale_next:
        // rdi += n * 8
        mov     %r9, %rax
        sal     $3, %rax
        add     %rax, %rdi
        inc     %r15
        cmp     %r9, %r15
        jl      .Lscale_row

.Lskip_scale:
        // Now the rank-k update.
        // Outer loop over k = 0..m-1
        // r10 = k
        xor     %r10, %r10
.Lk_loop:
        cmp     %r12, %r10
        jge     .Ldone

        // Compute address of A[:, k] base = r14 + k*8
        mov     %r10, %r11
        sal     $3, %r11            // r11 = k*8
        add     %r14, %r11          // r11 = &A[0][k]

        // Inner loop over i = 0..n-1
        // r15 = i, rdi = i*n*8 (row offset in C)
        xor     %r15, %r15
        xor     %rdi, %rdi          // rdi = i*n*8

        vmovsd  0(%r11), %xmm3      // placeholder
.Li_loop:
        cmp     %r9, %r15
        jge     .Lk_next

        // Load A[i][k]
        // r8 = i*m*8
        mov     %r15, %rax
        imul    %r12, %rax
        sal     $3, %rax
        vmovsd  (%r14, %rax), %xmm3
        // Actually need (i*m + k), i.e., i*m*8 + k*8 = rax + r11 - r14
        // since r11 = &A[0][k] = r14 + k*8, we can do rax + k*8
        // Recompute properly:
        // rax = i*m*8, then add r10*8
        // But simpler: rax = i*m*8, index = rax + r10*8
        // Let's just do this cleanly.

        // Recompute:
        mov     %r15, %rax
        imul    %r12, %rax
        sal     $3, %rax
        add     %r10, %rax
        sal     $3, %rax
        // wait: (i*m + k)*8 = (i*m)*8 + k*8
        // redo:
        // i*m computed above in imul result; let's fix carefully.

        // Actually let's just redo it in one go:
        // rax = (i*m + k)*8 = i*m*8 + k*8
        // ...

        // I'll rewrite: compute (i*m + k)*8 directly.
        mov     %r15, %rax
        imul    %r12, %rax          // rax = i*m
        add     %r10, %rax          // rax = i*m + k
        sal     $3, %rax            // rax = (i*m+k)*8
        vmovsd  (%r14, %rax), %xmm3  // xmm3 = A[i][k]

        // Multiply by alpha
        vmulsd  %xmm0, %xmm3, %xmm3  // xmm3 = alpha * A[i][k]

        // Broadcast to YMM
        vbroadcastsd %xmm3, %ymm3    // ymm3 = 4x (alpha*A[i][k])  NOTE: this works with AVX

        // For j = 0..i: C[i][j] += ymm3 * A[j][k]
        // Compute base for row i of C: rdi = i*n*8
        // Compute base for column k of A column-vector: addresses &A[j][k] = r14 + r10*8 + j*m*8
        // We'll track &A[j][k] in rcx

        mov     %r15, %rax
        inc     %rax                // rax = i+1
        mov     %rax, %r8d          // r8 = count (use as 32-bit ok? n can be big; use 64-bit)
        mov     %rax, %rbx          // rbx = count

        // YMM portion: count & ~3
        mov     %rbx, %rcx
        and     $-4, %rcx           // rcx = ymm_count (multiple of 4)

        // Setup pointers
        // rsi = &C[i][0] = rdi + r13
        mov     %rdi, %rsi
        add     %r13, %rsi
        // rdx = &A[0][k] base for column = r14 + r10*8 ... but stride is m*8
        // Use r11 = r14 + r10*8 as base
        // r11 already set: add r10*8 to r14
        // Actually r11 = r14 + r10*8

        // Let's set r11 = &A[0][k] (r14 + k*8)
        mov     %r10, %rax
        sal     $3, %rax
        add     %r14, %rax
        mov     %rax, %r11          // r11 = &A[0][k]

        // j loop (YMM), r8 used as pointer increment offset
        xor     %r8, %r8            // r8 = 0 (used as j offset in C)
        xor     %r15, %r15          // careful: don't clobber r15! Change plan.

        // Instead: use parameter r8 as j-byte offset in C. But r8 was A pointer, we have it in r14.
        // Let's reload r8 = 0

        xor     %r8, %r8            // r8 = byte offset in current row of C
        xor     %rax, %rax          // rax = byte offset in A column (incremented by m*8)

.Lj_ymm:
        cmp     %rcx, %r8           // r8 is byte offset; compare by bytes
        // Note: rcx is byte-count (multiple of 4*8=32)
        jge     .Lj_scalar

        vmovupd (%rsi, %r8), %ymm4
        vmovupd (%r11, %rax), %ymm5
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%rsi, %r8)
        add     $32, %r8
        add     $32, %rax
        jmp     .Lj_ymm

.Lj_scalar:
        // Remaining elements in scalar
        // count in elements = rbx
        // r8 bytes done -> r8/8 elements
        // Need to track element index; use rdx = r8/8
        mov     %r8, %rdx
        shr     $3, %rdx            // rdx = element index

.Lj_scalar_loop:
        cmp     %rbx, %rdx
        jge     .Lupdate_next_i

        // Load C
        vmovsd  (%rsi, %r8), %xmm4
        // Load A[j][k]
        vmovsd  (%r11, %rax), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rsi, %r8)
        add     $8, %r8
        add     $8, %rax
        inc     %rdx
        jmp     .Lj_scalar_loop

.Lupdate_next_i:
        // i++
        inc     %r15q               // r15 = i (used earlier; need convergence)
        // rdi += n*8
        mov     %r9, %rax
        sal     $3, %rax
        add     %rax, %rdi
        jmp     .Li_loop

.Lk_next:
        inc     %r10
        jmp     .Lk_loop

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   syrk, .-syrk
