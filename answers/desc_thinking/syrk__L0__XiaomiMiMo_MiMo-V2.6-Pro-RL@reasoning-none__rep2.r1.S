        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        // Args: rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
        //      rcx = C, r8 = A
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

        // Broadcast beta
        vbroadcastsd %xmm1, %ymm2   // ymm2 = 4x beta

        // Scale C: C[i][j] *= beta for j <= i
        xor     %rdi, %rdi          // rdi = i*n*8 (row i base offset in C)
        xor     %r15, %r15          // r15 = i

.Lscale_row:
        mov     %r15, %rax
        inc     %rax                // rax = i+1 elements
        cmp     $4, %rax
        jl      .Lscale_scalar

        // YMM part: count & ~3 elements (multiple of 4)
        mov     %rax, %rbx
        and     $-4, %rbx           // rbx = ymm element count
        shl     $3, %rbx            // rbx = byte count
        xor     %rsi, %rsi          // rsi = byte offset in row
.Lscale_ymm:
        vmovupd (%r13, %rdi, 1), %ymm3   // will fix addressing below
        // Actually use rdx = rdi+rsi
        // Simpler: use rdx as pointer
        jmp     .Lscale_ymm_fixed

.Lscale_ymm_fixed:
        // Compute base of row: rdx = r13 + rdi
        mov     %rdi, %rdx
        add     %r13, %rdx          // rdx = &C[i][0]
        xor     %rsi, %rsi          // rsi = byte offset
.Lscale_ymm_loop:
        cmp     %rbx, %rsi
        jge     .Lscale_ymm_done

        vmovupd (%rdx, %rsi), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%rdx, %rsi)
        add     $32, %rsi
        jmp     .Lscale_ymm_loop

.Lscale_ymm_done:
        // scalar remainder: rsi/8 elements done, need up to rax elements
        mov     %rsi, %rcx
        shr     $3, %rcx            // rcx = element index
        jmp     .Lscale_scalar_loop

.Lscale_scalar:
        xor     %rdx, %rdx
        mov     %rdi, %rdx
        add     %r13, %rdx          // rdx = &C[i][0]
        xor     %rcx, %rcx          // rcx = element index

.Lscale_scalar_loop:
        cmp     %rax, %rcx
        jge     .Lscale_next

        vmovsd  (%rdx, %rcx, 8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdx, %rcx, 8)
        inc     %rcx
        jmp     .Lscale_scalar_loop

.Lscale_next:
        mov     %r9, %rbx
        shl     $3, %rbx            // rbx = n*8
        add     %rbx, %rdi          // rdi += n*8
        inc     %r15
        cmp     %r9, %r15
        jl      .Lscale_row

.Lskip_scale:
        // Rank-k update: for k, for i, for j
        xor     %r10, %r10          // r10 = k

.Lk_loop:
        cmp     %r12, %r10
        jge     .Ldone

        // r11 = &A[0][k] = r14 + k*8
        mov     %r10, %r11
        shl     $3, %r11
        add     %r14, %r11          // r11 = &A[0][k]

        xor     %rdi, %rdi          // rdi = i*n*8
        xor     %r15, %r15          // r15 = i

.Li_loop:
        cmp     %r9, %r15
        jge     .Lk_next

        // Load A[i][k] = *(r14 + (i*m + k)*8)
        mov     %r15, %rax
        imul    %r12, %rax          // rax = i*m
        add     %r10, %rax          // rax = i*m + k
        shl     $3, %rax            // rax = (i*m+k)*8
        vmovsd  (%r14, %rax), %xmm3  // xmm3 = A[i][k]
        vmulsd  %xmm0, %xmm3, %xmm3  // xmm3 = alpha * A[i][k]
        vbroadcastsd %xmm3, %ymm3    // ymm3 = 4x (alpha*A[i][k])

        // rsi = &C[i][0] = r13 + rdi
        mov     %rdi, %rsi
        add     %r13, %rsi

        // rbx = i+1 (element count)
        mov     %r15, %rbx
        inc     %rbx

        // ymm portion: bytes multiple of 32
        mov     %rbx, %rcx
        and     $-4, %rcx           // rcx = ymm element count
        shl     $3, %rcx            // rcx = ymm byte count

        // rdx = byte offset in C row
        xor     %rdx, %rdx
        // rax = byte offset in A column (0, m*8, 2*m*8, ...)
        xor     %r8, %r8

.Lj_ymm:
        cmp     %rcx, %rdx
        jge     .Lj_scalar_start

        vmovupd (%rsi, %rdx), %ymm4
        vmovupd (%r11, %r8), %ymm5
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%rsi, %rdx)
        add     $32, %rdx
        add     $32, %r8
        jmp     .Lj_ymm

.Lj_scalar_start:
        // rdi2 = element index = rdx/8
        mov     %rdx, %rcx
        shr     $3, %rcx            // rcx = element index
        // Note: r8 is byte offset in A column; continue

.Lj_scalar:
        cmp     %rbx, %rcx
        jge     .Lj_next_i

        vmovsd  (%rsi, %rdx), %xmm4
        vmovsd  (%r11, %r8), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rsi, %rdx)
        add     $8, %rdx
        add     $8, %r8
        inc     %rcx
        jmp     .Lj_scalar

.Lj_next_i:
        inc     %r15
        mov     %r9, %rax
        shl     $3, %rax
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
