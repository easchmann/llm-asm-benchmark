.globl mm3
.type mm3, @function
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                  # align stack to 16

    # Save all pointer arguments in callee-saved registers
    # Stack layout after pushes: original arguments at 56,64,72,80,88,96(%rsp)
    movq 56(%rsp), %rbx            # A
    movq 64(%rsp), %rbp            # B
    movq 72(%rsp), %r12            # F
    movq 80(%rsp), %r13            # C
    movq 88(%rsp), %r14            # D
    movq 96(%rsp), %r15            # G

    # Now: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    # ---------- Product 1: E = A * B (ni x nk * nk x nj) ----------
    # Use rbx=A, rbp=B, r9=E
    # k-loop counter: use r11, r10 for q&~3

    xor %r10d, %r10d               # i = 0
.L1_i:
    cmp %rdi, %r10
    jge .L1_done

    # zero row i of E: E + i*nj*8
    mov %rsi, %rax
    imul %r10, %rax                # i*nj
    lea (%r9,%rax,8), %r11         # row pointer

    # zero vector part
    mov %rsi, %rax
    and $-4, %rax                  # nj & ~3
    vxorps %ymm0, %ymm0, %ymm0
    xor %ecx, %ecx
.L1_zero_vec:
    cmp %rax, %rcx
    jge .L1_zero_tail
    vmovups %ymm0, (%r11,%rcx,8)
    add $4, %rcx
    jmp .L1_zero_vec
.L1_zero_tail:
    cmp %rsi, %rcx
    jge .L1_zero_done
    movq $0, (%r11,%rcx,8)
    inc %rcx
    jmp .L1_zero_tail
.L1_zero_done:

    # k loop: for k=0..nk-1
    xor %r8d, %r8d                 # k = 0
.L1_k:
    cmp %rdx, %r8
    jge .L1_next_i

    # broadcast A[i][k] = A[(i*nk + k)*8]
    mov %rdx, %rax
    imul %r10, %rax
    add %r8, %rax
    vbroadcastsd (%rbx,%rax,8), %ymm0

    # pointer to B[k][*] = B + k*nj*8
    mov %rsi, %rax
    imul %r8, %rax
    lea (%rbp,%rax,8), %r12        # row of B

    # vector part
    mov %rsi, %rax
    and $-4, %rax
    xor %ecx, %ecx
.L1_vec:
    cmp %rax, %rcx
    jge .L1_scalar
    vmovups (%r11,%rcx,8), %ymm1
    vmovups (%r12,%rcx,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r11,%rcx,8)
    add $4, %rcx
    jmp .L1_vec

.L1_scalar:
    cmp %rsi, %rcx
    jge .L1_k_next
    movsd (%r11,%rcx,8), %xmm1
    movsd (%r12,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r11,%rcx,8)
    inc %rcx
    jmp .L1_scalar

.L1_k_next:
    inc %r8
    jmp .L1_k

.L1_next_i:
    inc %r10
    jmp .L1_i
.L1_done:

    # ---------- Product 2: F = C * D (nj x nm * nm x nl) ----------
    # r13=C, r14=D, r12=F (reload F from stack)
    movq 72(%rsp), %r12            # F

    # p=nj, r=nm, q=nl
    xor %r10d, %r10d               # i = 0
.L2_i:
    cmp %rsi, %r10
    jge .L2_done

    # zero row i of F: F + i*nl*8
    mov %rcx, %rax
    imul %r10, %rax                # i*nl
    lea (%r12,%rax,8), %r11        # row pointer

    mov %rcx, %rax
    and $-4, %rax
    vxorps %ymm0, %ymm0, %ymm0
    xor %ebx, %ebx
.L2_zero_vec:
    cmp %rax, %rbx
    jge .L2_zero_tail
    vmovups %ymm0, (%r11,%rbx,8)
    add $4, %rbx
    jmp .L2_zero_vec
.L2_zero_tail:
    cmp %rcx, %rbx
    jge .L2_zero_done
    movq $0, (%r11,%rbx,8)
    inc %rbx
    jmp .L2_zero_tail
.L2_zero_done:

    # k loop: for k=0..nm-1
    xor %r8d, %r8d                 # k = 0
.L2_k:
    cmp %r8, %r8
    jge .L2_next_i
    # use r8 as both loop counter and limit? no, keep original r8 in a saved reg
    # reload nm from original argument (was in r8, but we overwrote r8)
    # nm is still in rdi? no, rdi=ni. We saved original nm? Let's reload from stack argument
    # The original nm is at 40(%rsp)? No, arguments are at 56+8*idx. Actually nm is 8th arg, at 56+7*8=112(%rsp)? Let me recompute.
    # We pushed 6 regs (48 bytes) + 8 (alignment) = 56, so arguments relative to original rsp:
    # E was 9th arg at 8(%rsp), but after pushes it's at 8+56=64(%rsp)? No, the stack arguments are at original rsp+8, rsp+16, ...
    # After 6 pushes + sub 8, total offset is 56. So E at 8+56=64? No, original rsp+8 is now (current rsp)+56+8 = current rsp+64.
    # But we used 56(%rsp) for A which is correct: A was at original rsp+8, so now at 8+56=64? Wait, we did 6 pushes = 48, sub 8 = 56, so original rsp+8 is at current rsp+56+8 = current rsp+64.
    # But we used 56(%rsp) for A, which is wrong! Let's recalc.
    # On entry: rsp points to return address. Arguments: A at rsp+8, B at rsp+16, C at rsp+24, D at rsp+32, E at rsp+40, F at rsp+48, G at rsp+56.
    # Actually System V: first 6 args in registers, 7th (E) at rsp+8, 8th (A) at rsp+16, 9th (B) at rsp+24, 10th (C) at rsp+32, 11th (D) at rsp+40, 12th (G) at rsp+48.
    # Wait, the function signature: void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
    # So 7th param (E) is at rsp+8, 8th (A) at rsp+16, 9th (B) at rsp+24, 10th (F) at rsp+32, 11th (C) at rsp+40, 12th (D) at rsp+48, 13th (G) at rsp+56.
    # After 6 pushes (48 bytes) + sub 8 = 56 bytes, so:
    # A at 56(%rsp) = rsp+56 -> original rsp+16? No, current rsp = original rsp - 56, so original rsp+16 = current rsp+72. But we used 56(%rsp) = current rsp+56 = original rsp+0? That's wrong.
    # Let me recalc properly: we push 6 regs, each push decrements rsp by 8, so rsp decreases by 48. Then sub $8, rsp, so rsp decreased by 56 total.
    # Original rsp (before pushes) = entry rsp.
    # After pushes, current rsp = entry rsp - 56.
    # So argument at entry rsp+8 (E) is at current rsp+56+8 = current rsp+64.
    # argument at entry rsp+16 (A) is at current rsp+72.
    # argument at entry rsp+24 (B) is at current rsp+80.
    # argument at entry rsp+32 (F) is at current rsp+88.
    # argument at entry rsp+40 (C) is at current rsp+96.
    # argument at entry rsp+48 (D) is at current rsp+104.
    # argument at entry rsp+56 (G) is at current rsp+112.
    # So my previous offsets were wrong! I need to fix this.
    # Let me use correct offsets:
    # E is at 64(%rsp), A at 72(%rsp), B at 80(%rsp), F at 88(%rsp), C at 96(%rsp), D at 104(%rsp), G at 112(%rsp).

    # I'll rewrite the whole thing with correct offsets.

    # Actually, the best approach: save E, A, B, C, D, F, G in callee-saved regs immediately.
    # E is in r9 (register), A,B,F,C,D,G are on stack.
    # Let me load them into callee-saved regs:
    movq 72(%rsp), %rbx            # A
    movq 80(%rsp), %rbp            # B
    movq 88(%rsp), %r12            # F
    movq 96(%rsp), %r13            # C
    movq 104(%rsp), %r14           # D
    movq 112(%rsp), %r15           # G
    movq %r9, %r11                 # E (save in r11)

    # Now all pointer arguments are in callee-saved regs: rbx=A, rbp=B, r12=F, r13=C, r14=D, r15=G, r11=E
    # Original sizes: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm

    # ---------- Product 1: E = A * B ----------
    xor %r10d, %r10d               # i = 0
.P1_i:
    cmp %rdi, %r10
    jge .P1_done
    # zero row i of E (r11)
    mov %rsi, %rax
    imul %r10, %rax
    lea (%r11,%rax,8), %r9         # row of E
    mov %rsi, %rax
    and $-4, %rax
    vxorps %ymm0, %ymm0, %ymm0
    xor %ecx, %ecx
.P1_zero_vec:
    cmp %rax, %rcx
    jge .P1_zero_tail
    vmovups %ymm0, (%r9,%rcx,8)
    add $4, %rcx
    jmp .P1_zero_vec
.P1_zero_tail:
    cmp %rsi, %rcx
    jge .P1_zero_done
    movq $0, (%r9,%rcx,8)
    inc %rcx
    jmp .P1_zero_tail
.P1_zero_done:

    # k loop over nk (rdx)
    xor %r8d, %r8d                 # k=0
.P1_k:
    cmp %rdx, %r8
    jge .P1_next_i
    # broadcast A[i][k] = A[(i*nk + k)*8]
    mov %rdx, %rax
    imul %r10, %rax
    add %r8, %rax
    vbroadcastsd (%rbx,%rax,8), %ymm0
    # B[k][*] = B + k*nj*8
    mov %rsi, %rax
    imul %r8, %rax
    lea (%rbp,%rax,8), %r12        # row of B
    # vector part
    mov %rsi, %rax
    and $-4, %rax
    xor %ecx, %ecx
.P1_vec:
    cmp %rax, %rcx
    jge .P1_scalar
    vmovups (%r9,%rcx,8), %ymm1
    vmovups (%r12,%rcx,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r9,%rcx,8)
    add $4, %rcx
    jmp .P1_vec
.P1_scalar:
    cmp %rsi, %rcx
    jge .P1_k_next
    movsd (%r9,%rcx,8), %xmm1
    movsd (%r12,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9,%rcx,8)
    inc %rcx
    jmp .P1_scalar
.P1_k_next:
    inc %r8
    jmp .P1_k
.P1_next_i:
    inc %r10
    jmp .P1_i
.P1_done:

    # ---------- Product 2: F = C * D (nj x nm * nm x nl) ----------
    # r13=C, r14=D, r12=F (reload from stack)
    movq 88(%rsp), %r12            # F

    # p=nj (rsi), r=nm (r8), q=nl (rcx)
    xor %r10d, %r10d               # i=0
.P2_i:
    cmp %rsi, %r10
    jge .P2_done
    # zero row i of F
    mov %rcx, %rax
    imul %r10, %rax
    lea (%r12,%rax,8), %r9         # row of F
    mov %rcx, %rax
    and $-4, %rax
    vxorps %ymm0, %ymm0, %ymm0
    xor %ebx, %ebx
.P2_zero_vec:
    cmp %rax, %rbx
    jge .P2_zero_tail
    vmovups %ymm0, (%r9,%rbx,8)
    add $4, %rbx
    jmp .P2_zero_vec
.P2_zero_tail:
    cmp %rcx, %rbx
    jge .P2_zero_done
    movq $0, (%r9,%rbx,8)
    inc %rbx
    jmp .P2_zero_tail
.P2_zero_done:

    # k loop over nm (r8)
    # but r8 is nm, we can't overwrite it; save nm in a callee-saved reg first
    mov %r8, %rdi                  # save nm in rdi (we're done with ni)
    xor %r11d, %r11d               # k=0
.P2_k:
    cmp %rdi, %r11
    jge .P2_next_i
    # C[i][k] = C[(i*nm + k)*8], but nm is rdi now
    mov %rdi, %rax
    imul %r10, %rax
    add %r11, %rax
    vbroadcastsd (%r13,%rax,8), %ymm0
    # D[k][*] = D + k*nl*8
    mov %rcx, %rax
    imul %r11, %rax
    lea (%r14,%rax,8), %rbp        # row of D
    # vector part
    mov %rcx, %rax
    and $-4, %rax
    xor %ebx, %ebx
.P2_vec:
    cmp %rax, %rbx
    jge .P2_scalar
    vmovups (%r9,%rbx,8), %ymm1
    vmovups (%rbp,%rbx,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r9,%rbx,8)
    add $4, %rbx
    jmp .P2_vec
.P2_scalar:
    cmp %rcx, %rbx
    jge .P2_k_next
    movsd (%r9,%rbx,8), %xmm1
    movsd (%rbp,%rbx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9,%rbx,8)
    inc %rbx
    jmp .P2_scalar
.P2_k_next:
    inc %r11
    jmp .P2_k
.P2_next_i:
    inc %r10
    jmp .P2_i
.P2_done:

    # ---------- Product 3: G = E * F (ni x nj * nj x nl) ----------
    # r11=E, r12=F, r15=G, rdi=ni, rsi=nj, rcx=nl
    xor %r10d, %r10d               # i=0
.P3_i:
    cmp %rdi, %r10
    jge .P3_done
    # zero row i of G
    mov %rcx, %rax
    imul %r10, %rax
    lea (%r15,%rax,8), %r9         # row of G
    mov %rcx, %rax
    and $-4, %rax
    vxorps %ymm0, %ymm0, %ymm0
    xor %ebx, %ebx
.P3_zero_vec:
    cmp %rax, %rbx
    jge .P3_zero_tail
    vmovups %ymm0, (%r9,%rbx,8)
    add $4, %rbx
    jmp .P3_zero_vec
.P3_zero_tail:
    cmp %rcx, %rbx
    jge .P3_zero_done
    movq $0, (%r9,%rbx,8)
    inc %rbx
    jmp .P3_zero_tail
.P3_zero_done:

    # k loop over nj (rsi)
    xor %r8d, %r8d                 # k=0
.P3_k:
    cmp %rsi, %r8
    jge .P3_next_i
    # E[i][k] = E[(i*nj + k)*8]
    mov %rsi, %rax
    imul %r10, %rax
    add %r8, %rax
    vbroadcastsd (%r11,%rax,8), %ymm0
    # F[k][*] = F + k*nl*8
    mov %rcx, %rax
    imul %r8, %rax
    lea (%r12,%rax,8), %rbp        # row of F
    # vector part
    mov %rcx, %rax
    and $-4, %rax
    xor %ebx, %ebx
.P3_vec:
    cmp %rax, %rbx
    jge .P3_scalar
    vmovups (%r9,%rbx,8), %ymm1
    vmovups (%rbp,%rbx,8), %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r9,%rbx,8)
    add $4, %rbx
    jmp .P3_vec
.P3_scalar:
    cmp %rcx, %rbx
    jge .P3_k_next
    movsd (%r9,%rbx,8), %xmm1
    movsd (%rbp,%rbx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9,%rbx,8)
    inc %rbx
    jmp .P3_scalar
.P3_k_next:
    inc %r8
    jmp .P3_k
.P3_next_i:
    inc %r10
    jmp .P3_i
.P3_done:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
