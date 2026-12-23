# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Arguments (System V AMD64):
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# r8  = nm
# r9  = E
# stack: A, B, F, C, D, G  (in that order, at 16(%rsp), 24(%rsp), ... after prologue)
#
# Computes E = A*B (ni x nk * nk x nj = ni x nj)
#          F = C*D (nj x nm * nm x nl = nj x nl)
#          G = E*F (ni x nj * nj x nl = ni x nl)

    .text
    .globl mm3
    .type mm3,@function

mm3:
    # Save callee-saved registers we will use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi
    # stack alignment: we've pushed 8 regs (64 bytes) after the call's push of return addr (8 bytes)
    # total pushed so far: 8*8 = 64, plus return addr 8 = 72, rsp%16 == 8 before this push sequence completion;
    # Let's not worry about strict 16-byte alignment since we don't call anything and don't use movaps on stack.

    # Named registers for sizes:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Save sizes into stable registers
    mov %rdi, %r10      # r10 = ni
    mov %rsi, %r11      # r11 = nj
    mov %rdx, %rbx      # rbx = nk
    mov %rcx, %r12      # r12 = nl
    mov %r8,  %r13      # r13 = nm
    mov %r9,  %r14       # r14 = E pointer

    # Load pointer args from stack (original stack, before our pushes)
    # Original frame (at entry to mm3, before any push): 
    #   8(%rsp) = return address... actually let's compute relative to our pushes.
    # We pushed 8 registers (64 bytes) after entry. At entry, args beyond registers were:
    #   8(%rsp_entry)  = A
    #   16(%rsp_entry) = B
    #   24(%rsp_entry) = F
    #   32(%rsp_entry) = C
    #   40(%rsp_entry) = D
    #   48(%rsp_entry) = G
    # where rsp_entry is rsp value right after the 'call' instruction (i.e. before our pushes),
    # meaning 0(%rsp_entry) = return address.
    # After 8 pushes (64 bytes), current rsp = rsp_entry - 64.
    # So A is at 64+8=72(%rsp), B at 80(%rsp), F at 88(%rsp), C at 96(%rsp), D at 104(%rsp), G at 112(%rsp)

    mov 72(%rsp), %r15   # r15 = A
    mov 80(%rsp), %rbp   # rbp = B
    mov 88(%rsp), %rax   # rax = F  (will move to a stable reg)
    push %rax            # temporarily save F on stack
    mov 96(%rsp+8), %rax # placeholder, fix below
    # The push above shifted offsets; let's instead load everything first without extra pushes.
    pop %rax
    mov %rax, %r9         # r9 = F  (reuse r9 now that E is saved in r14)

    mov 96(%rsp), %rcx    # rcx = C
    mov 104(%rsp), %rdx   # rdx = D
    mov 112(%rsp), %rsi   # rsi = G

    # Now registers:
    # r10 = ni, r11 = nj, rbx = nk, r12 = nl, r13 = nm
    # r14 = E, r15 = A, rbp = B, r9 = F, rcx = C, rdx = D, rsi = G

    # We need more free regs for loop indices; use r8, rdi, rax, and stack-spill if needed.
    # Let's allocate local stack slots for pointers we need to keep across loops,
    # since we have many values. We'll spill some matrix pointers to stack.

    sub $64, %rsp
    # slot layout (writing matrix base pointers & sizes we need repeatedly)
    mov %r10, 0(%rsp)    # ni
    mov %r11, 8(%rsp)    # nj
    mov %rbx, 16(%rsp)   # nk
    mov %r12, 24(%rsp)   # nl
    mov %r13, 32(%rsp)   # nm
    mov %r14, 40(%rsp)   # E
    mov %r15, 48(%rsp)   # A
    mov %rbp, 56(%rsp)   # B

    # Now compute addresses for F, C, D, G - need another area
    sub $32, %rsp
    mov %r9,  0(%rsp)    # F
    mov %rcx, 8(%rsp)    # C
    mov %rdx, 16(%rsp)   # D
    mov %rsi, 24(%rsp)   # G

    # ---------- Phase 1: E = A * B  (ni x nk) * (nk x nj) -> ni x nj ----------
    # for i in 0..ni-1:
    #   for j in 0..nj-1:
    #     sum = 0
    #     for k in 0..nk-1:
    #       sum += A[i*nk+k] * B[k*nj+j]
    #     E[i*nj+j] = sum

    mov 0(32+%rsp), %r10   # placeholder fix below -- will rewrite cleanly
    jmp phase1_start

phase1_start:
    mov 32(%rsp), %rax     # reload D pointer area base? -- cleanup: redo addressing properly below
    # NOTE: Due to complexity, restart with clean, explicit stack offsets.
    jmp real_start

real_start:
    # Stack layout now: [rsp+0..31] = F, C, D, G (8 bytes each)
    #                    [rsp+32..95] = ni, nj, nk, nl, nm, E, A, B (8 bytes each)
    # Total extra stack used: 96 bytes

    mov 32(%rsp), %r10   # ni
    mov 40(%rsp), %r11   # nj
    mov 48(%rsp), %rbx   # nk
    mov 56(%rsp), %r12   # nl
    mov 64(%rsp), %r13   # nm
    mov 72(%rsp), %r14   # E
    mov 80(%rsp), %r15   # A
    mov 88(%rsp), %rbp   # B

    xor %rax, %rax        # rax = i
.p1_i_loop:
    cmp %r10, %rax
    jge .p1_i_done
    xor %rcx, %rcx         # rcx = j
.p1_j_loop:
    cmp %r11, %rcx
    jge .p1_j_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator (we'll do scalar reduction via sum in xmm0 for simplicity)
    vxorpd %xmm0, %xmm0, %xmm0

    # compute base addresses:
    # A_row = A + i*nk  (elements), B col = B + j, stride nj
    mov %rax, %rdx
    imul %rbx, %rdx        # rdx = i*nk
    lea (%r15,%rdx,8), %r8 # r8 = &A[i*nk]   (A row pointer, advances by 8 bytes per k)

    mov %rcx, %rdx         # rdx = j
    # B element (k,j) at B + k*nj + j
    xor %rsi, %rsi          # rsi = k
.p1_k_loop:
    cmp %rbx, %rsi
    jge .p1_k_done
    vmovsd (%r8,%rsi,8), %xmm1      # A[i*nk+k]
    # B[k*nj+j] = B + (k*nj+j)*8
    mov %rsi, %r9
    imul %r11, %r9          # r9 = k*nj
    add %rdx, %r9           # r9 += j
    mov 0(%rsp), %rdi       # just to keep rdi free check -- rdi unused here; load B pointer base
    # Actually B pointer is in %rbp
    vmovsd (%rbp,%r9,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    inc %rsi
    jmp .p1_k_loop
.p1_k_done:
    # store E[i*nj+j]
    mov %rax, %r9
    imul %r11, %r9
    add %rcx, %r9
    vmovsd %xmm0, (%r14,%r9,8)

    inc %rcx
    jmp .p1_j_loop
.p1_j_done:
    inc %rax
    jmp .p1_i_loop
.p1_i_done:

    # ---------- Phase 2: F = C * D  (nj x nm) * (nm x nl) -> nj x nl ----------
    mov 0(%rsp), %r14    # F pointer
    mov 8(%rsp), %r15    # C pointer
    mov 16(%rsp), %rbp   # D pointer
    # sizes: nj = %r11, nm = %r13, nl = %r12

    xor %rax, %rax         # rax = row index p (0..nj-1)
.p2_i_loop:
    cmp %r11, %rax
    jge .p2_i_done
    xor %rcx, %rcx          # rcx = col index q (0..nl-1)
.p2_j_loop:
    cmp %r12, %rcx
    jge .p2_j_done

    vxorpd %xmm0, %xmm0, %xmm0

    mov %rax, %rdx
    imul %r13, %rdx          # rdx = p*nm
    lea (%r15,%rdx,8), %r8   # r8 = &C[p*nm]

    xor %rsi, %rsi            # rsi = k (0..nm-1)
.p2_k_loop:
    cmp %r13, %rsi
    jge .p2_k_done
    vmovsd (%r8,%rsi,8), %xmm1    # C[p*nm+k]
    mov %rsi, %r9
    imul %r12, %r9             # r9 = k*nl
    add %rcx, %r9               # r9 += q
    vmovsd (%rbp,%r9,8), %xmm2  # D[k*nl+q]
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    inc %rsi
    jmp .p2_k_loop
.p2_k_done:
    mov %rax, %r9
    imul %r12, %r9
    add %rcx, %r9
    vmovsd %xmm0, (%r14,%r9,8)

    inc %rcx
    jmp .p2_j_loop
.p2_j_done:
    inc %rax
    jmp .p2_i_loop
.p2_i_done:

    # ---------- Phase 3: G = E * F  (ni x nj) * (nj x nl) -> ni x nl ----------
    mov 72(%rsp), %r15    # E pointer (reload, base of E)
    mov 0(%rsp), %rbp     # F pointer
    mov 24(%rsp), %r14    # G pointer
    # sizes: ni = %r10, nj = %r11, nl = %r12

    xor %rax, %rax          # rax = i
.p3_i_loop:
    cmp %r10, %rax
    jge .p3_i_done
    xor %rcx, %rcx            # rcx = l
.p3_j_loop:
    cmp %r12, %rcx
    jge .p3_j_done

    vxorpd %xmm0, %xmm0, %xmm0

    mov %rax, %rdx
    imul %r11, %rdx           # rdx = i*nj
    lea (%r15,%rdx,8), %r8    # r8 = &E[i*nj]

    xor %rsi, %rsi              # rsi = k (0..nj-1)
.p3_k_loop:
    cmp %r11, %rsi
    jge .p3_k_done
    vmovsd (%r8,%rsi,8), %xmm1      # E[i*nj+k]
    mov %rsi, %r9
    imul %r12, %r9               # r9 = k*nl
    add %rcx, %r9                 # r9 += l
    vmovsd (%rbp,%r9,8), %xmm2    # F[k*nl+l]
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    inc %rsi
    jmp .p3_k_loop
.p3_k_done:
    mov %rax, %r9
    imul %r12, %r9
    add %rcx, %r9
    vmovsd %xmm0, (%r14,%r9,8)

    inc %rcx
    jmp .p3_j_loop
.p3_j_done:
    inc %rax
    jmp .p3_i_loop
.p3_i_done:

    add $96, %rsp
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mm3, .-mm3
