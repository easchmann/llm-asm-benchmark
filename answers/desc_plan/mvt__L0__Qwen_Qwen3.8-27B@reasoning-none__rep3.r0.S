# x86-64 System V ABI
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)

.text
.globl mvt

mvt:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    # Save n in %rax (we'll use %rax for loop counters and temps)
    # Keep %rdi-%r9 as bases where possible, but we'll re-assign
    # Let's use:
    # %rax = n
    # %rbx = x1 base
    # %rcx = x2 base
    # %rdx = y_1 base
    # %rdi = y_2 base
    # %r8  = A base
    # %r9  = temp (i index)
    # %r10 = temp (j index or offset)
    # %r11 = temp (row pointer)

    mov %rdi, %rax      # n
    mov %rsi, %rbx      # x1
    mov %rdx, %rcx      # x2
    mov %rcx, %rdx      # y_1 (was %rcx, now in %rdx)
    mov %r8,  %rdi      # y_2 (was %r8, now in %rdi)
    # A is in %r9 already, keep it in %r8
    mov %r9, %r8        # A base

    # If n == 0, return (though problem says n >= 1)
    test %rax, %rax
    jz 1f

    # ========== LOOP 1: x1[i] += sum_j A[i*n+j] * y_1[j] ==========
    # Outer loop: i = 0 to n-1
    xor %r9, %r9        # i = 0
.L1_outer:
    # r9 = i
    # Compute row offset: i * n * 8
    # r10 = i * n
    mov %rax, %r10
    imul %r9, %r10      # r10 = i * n
    # r11 = pointer to A[i*n]
    lea (8 * %r10)(%r8), %r11   # r11 = A + i*n*8

    # Inner loop: j = 0 to n-1, accumulate A[i*n+j] * y_1[j]
    # Vectorized with AVX (4 doubles at a time) + scalar remainder
    xor %r10, %r10      # j = 0
    vzeroall            # clear all XMM/YMM registers (or just the ones we need)
    vzeroaps %ymm0      # accumulator for vector part
    vzeroaps %xmm1      # scalar accumulator (low 64 bits)

    # Vector loop: process 4 doubles at a time
    # n_vec = n - (n % 4)
    mov %rax, %r11
    and $~3, %r11       # n_vec
    # loop while j < n_vec
    # r10 = j
    # r11 = n_vec (limit for vector loop)
.L1_vec_loop:
    cmp %r11, %r10
    jae .L1_scalar_start

    # Load y_1[j..j+3]
    # Address: rdx + j*8
    lea (%rdx, %r10, 8), %r12
    vmovupd 0*8(%r12), %ymm2    # y_1[j..j+3]

    # Load A[i*n + j..j+3]
    # Address: r11 (which is A + i*n*8) + j*8
    # Wait, r11 was used for n_vec. Let me re-use.
    # We have r8 = A base, r9 = i.
    # Let's use a temp register for the A row pointer.
    # Actually, let's recompute:
    # We need A + i*n*8 + j*8
    # Let's use r13 for the A row pointer
    # But r13 is callee-saved. We haven't pushed it. Let's push callee-saved regs at the start.

    # Let me restart with proper callee-saved register handling.

    # Actually, the plan said no callee-saved, but we need more than 6 GP regs.
    # Let's use:
    # %rax, %rbx, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11, %r12, %r13, %r14, %r15
    # Push: rbx, r12, r13, r14, r15 (and maybe rbp if we use it, but we won't)

    # Let me rewrite with proper prologue.

    # Actually, let me just use the registers we have and be careful.
    # Available caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15
    # That's 13 GP registers! We have plenty.
    # The issue was I thought only rax, r10, r11 were free, but ALL of r8-r15 are caller-saved!
    # In System V ABI, the caller-saved integer registers are: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15
    # Wait, r12-r15 are callee-saved!
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # Callee-saved: rbx, rbp, r12, r13, r14, r15
    # So I have 9 caller-saved GP registers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # That's exactly 9. I need 9+ registers. Let me count what I need:
    # n, x1, x2, y1, y2, A, i, j, a_row_ptr, vec_limit = 10
    # I need 10. I have 9. So I need to save one callee-saved register.
    # Let me save rbx.

    # Restart:

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    mov %rsp, %rbp      # optional, but for safety

    # Now I have more registers. Let me allocate:
    # %rax = n
    # %rbx = x1 base
    # %rcx = x2 base
    # %rdx = y_1 base
    # %rdi = y_2 base
    # %r8  = A base
    # %r9  = i (outer loop)
    # %r10 = j (inner loop)
    # %r11 = a_row_ptr (A + i*n*8)
    # %r12 = vec_limit (n - n%4) for loop 1
    # %r13 = temp
    # %r14 = temp
    # %r15 = temp
    # %rbp = saved frame pointer (we can use it as temp since we set it)

    # Let me re-do the function body properly.
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx

    # OK let me just write the full correct version now.

    # Proper approach:
    # Push callee-saved registers we use: rbx, r12, r13, r14, r15
    # Use rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11 as the 9 caller-saved
    # Map:
    # rax = n
    # rbx = x1
    # rcx = x2
    # rdx = y1
    # rdi = y2
    # r8  = A
    # r9  = i
    # r10 = j
    # r11 = a_row_ptr
    # r12 = vec_limit
    # r13 = temp
    # r14 = temp
    # r15 = temp

    # This works. Let me write it.

    # Actually, the code above already had the structure. Let me just write the complete correct file.

    # I'll use a cleaner approach.
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rax      # rax = n
    mov %rsi, %rbx      # rbx = x1
    mov %rdx, %rcx      # rcx = x2
    mov %rcx, %rdx      # rdx = y1 (original rcx was y1, but rcx is now x2... wait)

    # Original mapping:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A

    mov %rcx, %rdx      # rdx = y_1
    mov %r8,  %rdi      # rdi = y_2
    mov %r9, %r8        # r8 = A

    test %rax, %rax
    jz .L_done

    # ===== LOOP 1 =====
    xor %r9, %r9        # i = 0
.L1_outer:
    # r9 = i
    # Compute i * n
    mov %rax, %r10
    imul %r9, %r10      # r10 = i * n
    # r11 = A + i*n*8
    lea (%r8, %r10, 8), %r11

    # Vector + scalar inner loop
    xor %r10, %r10      # j = 0
    vzeroaps %ymm0      # vector accumulator
    vzeroaps %xmm1      # scalar accumulator

    # Vector limit
    mov %rax, %r12
    and $~3, %r12       # r12 = n - (n % 4)

    # Vector loop
.L1_vec:
    cmp %r12, %r10
    jae .L1_scalar
    # r10 = j, r12 = limit
    # Load y1[j..j+3]
    lea (%rdx, %r10, 8), %r13
    vmovupd 0*8(%r13), %ymm2
    # Load A[r11 + j*8 ..]
    lea (%r11, %r10, 8), %r14
    vmovupd 0*8(%r14), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    add $4, %r10
    jmp .L1_vec

.L1_scalar:
    cmp %rax, %r10
    jae .L1_finish
    # r10 = j
    # Load y1[j]
    lea (%rdx, %r10, 8), %r13
    vmovsd 0*8(%r13), %xmm2
    # Load A[r11 + j*8]
    lea (%r11, %r10, 8), %r14
    vmovsd 0*8(%r14), %xmm3
    vmulpd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    add $1, %r10
    jmp .L1_scalar

.L1_finish:
    # Sum ymm0 horizontally
    # ymm0 = [a0, a1, a2, a3]
    # Move to xmm0
    vmovdqa %xmm0, %xmm4    # lower half
    vextractf128 %xmm5, %ymm0, 1  # upper half
    vaddpd %xmm4, %xmm5, %xmm4    # [a0+a2, a1+a3]
    vshufpd $1, %xmm4, %xmm4      # [a1+a3, a0+a2, ...]
    vaddpd %xmm4, %xmm5, %xmm5    # [a0+a1+a2+a3, ...]
    # Now xmm5 has the sum in low double
    # Add scalar accumulator
    vaddsd %xmm1, %xmm5, %xmm5
    # Add to x1[i]
    lea (%rbx, %r9, 8), %r13
    vmovsd 0*8(%r13), %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, 0*8(%r13)
    add $1, %r9
    cmp %rax, %r9
    jl .L1_outer

    # ===== LOOP 2 =====
    xor %r9, %r9        # i = 0
.L2_outer:
    # r9 = i
    # Inner loop: j = 0 to n-1
    # acc = 0
    vzeroaps %xmm0      # scalar accumulator
    xor %r10, %r10      # j = 0
.L2_inner:
    cmp %rax, %r10
    jae .L2_finish
    # r10 = j
    # A[j*n + i]
    mov %rax, %r11
    imul %r10, %r11     # r11 = j * n
    add %r9, %r11       # r11 = j*n + i
    lea (%r8, %r11, 8), %r13   # A + (j*n+i)*8
    # y2[j]
    lea (%rdi, %r10, 8), %r14  # y2 + j*8
    vmovsd 0*8(%r13), %xmm1
    vmovsd 0*8(%r14), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add $1, %r10
    jmp .L2_inner

.L2_finish:
    # Add to x2[i]
    lea (%rcx, %r9, 8), %r13
    vmovsd 0*8(%r13), %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, 0*8(%r13)
    add $1, %r9
    cmp %rax, %r9
    jl .L2_outer

.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .note.GNU-stack,"",@progbits
