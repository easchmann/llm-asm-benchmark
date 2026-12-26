    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
trmm:
    push %rbx
    push %r12

    # Keep alpha in ymm0 broadcast for all vector ops
    vbroadcastsd %xmm0, %ymm0

    # r12 = n & -4  (vector count)
    mov %rsi, %r12
    and $-4, %r12

    xor %r9, %r9            # i = 0
.Lrow_loop:
    cmp %r9, %rdi
    jle .Ldone              # if i >= m exit

    # k = i+1
    lea 1(%r9), %r11

    # Compute B_row_i pointer: r8 = B + 8*n*i
    mov %rcx, %r8
    imul %rsi, %r9
    lea (%r8,%r9,8), %r8    # r8 = &B[i][0]
    xor %r9, %r9            # (restore i if needed, not needed now)

    # We need i stored for later; keep in r9 but we've overwritten with imul result
    # Fix: Need r9 as i after the imul. So do it differently:
    # Actually can keep i in r9 and recompute r8 each iteration properly.

    # Re-do this cleanly:
    # r9 = i
    # B_row pointer = B + 8*n*i
    imul %rsi, %r9
    lea (%rcx,%r9,8), %r8   # r8 = &B[i][0]
    # Now restore i (since r9 was overwritten)
    xor %r9, %r9
    # Find i again — not easy, so store i in another reg.
    # Best: keep i in r13, but it's callee-saved too. Push it.
    # Simple alternative: Keep i in a callee-saved register. Use r13.
    push %r13
    # r13 = i, start at 0
    xor %r13, %r13
    jmp .Lrow_loop_start

.Lrow_loop_start:
    # i = r13
    # for (k=i+1; k<m; k++) 
    lea 1(%r13), %r11
    jmp .Lk_loop_check

.Lk_loop:
    # rax = &A[k][i] = A + 8*(k*m + i)
    mov %r11, %rax          # k
    imul %rdi, %rax         # k*m
    add %r13, %rax          # k*m + i
    shl $3, %rax
    add %rdx, %rax          # &A[k][i]

    # broadcast A[k][i]
    vbroadcastsd (%rax), %ymm2

    # r10 = &B[k][0] = B + 8*n*k
    mov %r11, %r10
    imul %rsi, %r10
    lea (%rcx,%r10,8), %r10

    # vector part: j=0..r12 step 4
    xor %ebx, %ebx          # j=0
.Lvec_loop:
    cmp %r12, %rbx
    jge .Lscalar_loop

    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vfmadd231pd %ymm2, %ymm4, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    add $4, %rbx
    jmp .Lvec_loop

.Lscalar_loop:
    cmp %rsi, %rbx
    jge .Lk_next

    movsd (%r8,%rbx,8), %xmm3
    movsd (%r10,%rbx,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r8,%rbx,8)

    inc %rbx
    jmp .Lscalar_loop

.Lk_next:
    inc %r11
.Lk_loop_check:
    cmp %rdi, %r11
    jl .Lk_loop

    # After k loop: scale by alpha
    xor %ebx, %ebx
.Lscale_vec:
    cmp %r12, %rbx
    jge .Lscale_scalar
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add $4, %rbx
    jmp .Lscale_vec

.Lscale_scalar:
    cmp %rsi, %rbx
    jge .Lrow_done
    movsd (%r8,%rbx,8), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%r8,%rbx,8)
    inc %rbx
    jmp .Lscale_scalar

.Lrow_done:
    # advance i
    inc %r13
    cmp %rdi, %r13
    jl .Lrow_loop_start

    # cleanup
    pop %r13
    vzeroupper
    pop %r12
    pop %rbx
    ret

.Ldone:
    vzeroupper
    pop %r12
    pop %rbx
    ret
