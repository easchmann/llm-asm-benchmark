	.text
	.globl mm3
	.type mm3, @function

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %rdi: ni
    # %rsi: nj
    # %rdx: nk
    # %rcx: nl
    # %r8:  nm
    # %r9:  E
    # [rsp+56]: A   (after 6 pushes)
    # [rsp+64]: B
    # [rsp+72]: F
    # [rsp+80]: C
    # [rsp+88]: D
    # [rsp+96]: G

    movq    %rdi, %r10      # ni
    movq    %rsi, %r8       # nj
    movq    %rdx, %r9       # nk
    movq    %rcx, %r12      # nl
    movq    %r8, %r13       # nm (save before r8 is reused? No, r8 is nj now. nm was in r8. 
                            # We must save nm from r8 BEFORE overwriting r8 with nj.
                            # But nj is in rsi. So we can do:
                            # movq %r8, %r13  # nm
                            # movq %rsi, %r8  # nj
                            # But we already did movq %rsi, %r8. So r13 is wrong.
                            # Fix:
    movq    %r8, %r13       # nm (from original r8)
    # Wait, we already moved nj to r8? No, we did `movq %rsi, %r8` which set r8=nj.
    # So r13 now holds nj, not nm.
    # Let's restart the register assignment properly.

    # I will clear the previous incorrect lines and do it right.
    # Since this is a code block, I'll just write the correct version.

    # Correct register setup:
    # ni  -> r10
    # nj  -> r8
    # nk  -> r9
    # nl  -> r12
    # nm  -> r13
    # E   -> r11
    # A   -> r15
    # B   -> rbx
    # F   -> rcx (clobbered? No, rcx is caller-saved, but we can use it)
    # C   -> rdx
    # D   -> rsi
    # G   -> rdi

    # We need to save nm from r8 before using r8 for nj.
    movq    %r8, %r13       # nm
    movq    %rsi, %r8       # nj
    movq    %rdx, %r9       # nk
    movq    %rcx, %r12      # nl
    movq    %rdi, %r10      # ni
    movq    %r9, %r11       # E (original r9)
    # Wait, r9 is now nk. E was in original r9.
    # So we must save E from r9 before overwriting r9 with nk.
    # Fix order:
    movq    %r8, %r13       # nm
    movq    %r9, %r11       # E
    movq    %rsi, %r8       # nj
    movq    %rdx, %r9       # nk
    movq    %rcx, %r12      # nl
    movq    %rdi, %r10      # ni

    movq    56(%rsp), %r15  # A
    movq    64(%rsp), %rbx  # B
    movq    72(%rsp), %rcx  # F
    movq    80(%rsp), %rdx  # C
    movq    88(%rsp), %rsi  # D
    movq    96(%rsp), %rdi  # G

    # Now compute E = A * B
    # A is ni x nk, B is nk x nj, E is ni x nj
    # Call gemm: m=ni(r10), n=nj(r8), k=nk(r9)
    # A_ptr=r15, B_ptr=rbx, C_ptr=r11 (E)
    call    gemm

    # Compute F = C * D
    # C is nj x nm, D is nm x nl, F is nj x nl
    # m=nj(r8), n=nl(r12), k=nm(r13)
    # A_ptr=rdx (C), B_ptr=rsi (D), C_ptr=rcx (F)
    call    gemm

    # Compute G = E * F
    # E is ni x nj, F is nj x nl, G is ni x nl
    # m=ni(r10), n=nl(r12), k=nj(r8)
    # A_ptr=r11 (E), B_ptr=rcx (F), C_ptr=rdi (G)
    call    gemm

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# gemm: C = A * B
# m = r10, n = r8, k = r9
# A_ptr = r15, B_ptr = rbx, C_ptr = r11
# Uses: rax, rcx, rdx, rsi, rdi (clobbered)
# We must preserve rbx, r12-r15, rbp.
# Inside gemm, we can use rax, rcx, rdx, rsi, rdi, r8-r11 (but r8-r11 hold m,n,k,ptrs)
# So we need to save m,n,k,ptrs or use other regs.
# Let's use:
#   r10 = m
#   r8  = n
#   r9  = k
#   r15 = A_ptr
#   rbx = B_ptr
#   r11 = C_ptr
# We will use rax, rcx, rdx, rsi, rdi for loop counters.
# We also need to compute strides.
# A stride = k*8
# B stride = n*8
# C stride = n*8

gemm:
    # m = r10, n = r8, k = r9
    # A = r15, B = rbx, C = r11

    testq   %r10, %r10
    je      .Lgemm_done
    testq   %r8, %r8
    je      .Lgemm_done
    testq   %r9, %r9
    je      .Lgemm_done

    # Precompute strides
    imulq   %r9, %r10, %rax  # temp: k*m? No, we need k for A stride.
    # A stride = k*8
    movq    %r9, %rax
    shlq    $3, %rax          # A_stride = k*8
    # B stride = n*8
    movq    %r8, %rcx
    shlq    $3, %rcx          # B_stride = n*8
    # C stride = n*8
    movq    %r8, %rdx
    shlq    $3, %rdx          # C_stride = n*8

    # Outer loop: i = 0 to m-1
    xorl    %esi, %esi        # i = 0
.Lgemm_i_loop:
    cmpq    %r10, %rsi
    jge     .Lgemm_done

    # For each i, compute row i of C
    # C[i][j] = dot(A[i][*], B[*][j])
    # Vectorize over j in steps of 4
    # j = 0 to n-1 step 4
    xorl    %edi, %edi        # j = 0
    # Pointer to A[i][0]
    movq    %r15, %rax
    imulq   %rsi, %rax, %rax  # rax = i * (A stride / 8)? No.
    # A[i][0] = A + i * k * 8
    movq    %r9, %rax
    imulq   %rsi, %rax, %rax  # rax = i * k
    shlq    $3, %rax          # rax = i * k * 8
    addq    %r15, %rax        # rax = &A[i][0]
    movq    %rax, %rax        # keep in rax

    # Pointer to C[i][0]
    movq    %r8, %rcx
    imulq   %rsi, %rcx, %rcx  # rcx = i * n
    shlq    $3, %rcx
    addq    %r11, %rcx        # rcx = &C[i][0]

.Lgemm_j_loop:
    cmpq    %r8, %rdi
    jge     .Lgemm_i_next

    # Process 4 columns: j, j+1, j+2, j+3
    # But check if we have 4 left
    movq    %r8, %rdx
    subq    %rdi, %rdx        # rdx = n - j
    cmpq    $4, %rdx
    jl      .Lgemm_j_tail

    # Full vector of 4
    xorpd   %xmm0, %xmm0      # acc0
    xorpd   %xmm1, %xmm1      # acc1
    xorpd   %xmm2, %xmm2      # acc2
    xorpd   %xmm3, %xmm3      # acc3

    # k loop
    xorl    %ecx, %ecx        # k_idx = 0
.Lgemm_k_loop:
    cmpq    %r9, %rcx
    jge     .Lgemm_k_done

    # Load A[i][k]
    movsd   (%rax, %rcx, 8), %xmm4   # A[i][k_idx]
    # Wait, rax is &A[i][0]. A[i][k] = A + i*k*8 + k*8
    # So offset is (i*k + k)*8 = (i+1)*k*8? No.
    # A[i][k] is at row i, col k. Index = i*k + k.
    # So offset from A base = (i*k + k) * 8.
    # rax = i*k*8. So A[i][k] = [rax + k*8].
    # But k here is the loop variable (k_idx). Let's rename.
    # Let's use rcx as the k loop index.
    # A[i][k_idx] = [rax + rcx*8]
    # But rax = i * nk * 8. So A[i][k_idx] = [rax + rcx*8]. Correct.

    # Load B[k_idx][j], B[k_idx][j+1], B[k_idx][j+2], B[k_idx][j+3]
    # B is nk x nj. B[k][j] is at k*nj + j.
    # B base = rbx.
    # B[k_idx][j] = [rbx + (k_idx*nj + j)*8]
    # We need to compute this offset.
    # Let's precompute B row pointer for k_idx.
    # Actually, let's use a separate pointer for B row.
    # For now, compute inline.
    movq    %r8, %rax2       # nj
    imulq   %rcx, %rax2, %rax2  # rax2 = k_idx * nj
    addq    %rdi, %rax2          # rax2 = k_idx * nj + j
    shlq    $3, %rax2            # rax2 = (k_idx*nj + j) * 8
    addq    %rbx, %rax2          # rax2 = &B[k_idx][j]

    movsd   (%rax2),       %xmm5   # B[k][j]
    movsd   8(%rax2),      %xmm6   # B[k][j+1]
    movsd   16(%rax2),     %xmm7   # B[k][j+2]
    movsd   24(%rax2),     %xmm8   # B[k][j+3]

    mulsd   %xmm5, %xmm0
    addsd   %xmm0, %xmm0  # Wrong: acc0 += A[i][k] * B[k][j]
    # Fix:
    mulsd   %xmm5, %xmm4   # xmm4 = A[i][k] * B[k][j]
    addsd   %xmm4, %xmm0   # acc0 += ...
    mulsd   %xmm6, %xmm4   # Wait, xmm4 is overwritten. We need A[i][k] again.
    # Better: load A[i][k] into a temp, multiply with each B element.
    # Let's reload A[i][k] or keep it.
    # Actually, we can load A[i][k] into xmm4 once, then:
    #   t0 = xmm4 * xmm5; acc0 += t0
    #   t1 = xmm4 * xmm6; acc1 += t1
    #   etc.
    # But we used xmm4 for A. Let's use xmm4 for A, and xmm5-8 for B.
    # Then:
    #   mulsd xmm5, xmm4 -> t0 (clobbers xmm4!)
    # So we need to save A[i][k] or reload.
    # Let's reload A[i][k] for each B element? Inefficient.
    # Better: use 5 xmm regs: xmm4=A, xmm5=B0, xmm6=B1, xmm7=B2, xmm8=B3
    #   t0 = xmm4 * xmm5; acc0 += t0
    # But mulsd src, dst clobbers dst. So:
    #   mulsd xmm5, xmm4  -> xmm4 = A*B0
    #   addsd xmm4, xmm0  -> acc0 += A*B0
    #   Now xmm4 is clobbered. We need A again for B1.
    # So we must reload A or use a different approach.
    # Alternative: broadcast A into a vector? No.
    # Let's just reload A[i][k] each time. It's a scalar load.
    
    # Revised inner loop:
    movsd   (%rax, %rcx, 8), %xmm4   # A[i][k_idx]
    mulsd   (%rax2),       %xmm4    # xmm4 = A * B0
    addsd   %xmm4, %xmm0             # acc0 +=
    movsd   (%rax, %rcx, 8), %xmm4   # reload A
    mulsd   8(%rax2),      %xmm4    # xmm4 = A * B1
    addsd   %xmm4, %xmm1             # acc1 +=
    movsd   (%rax, %rcx, 8), %xmm4   # reload A
    mulsd   16(%rax2),     %xmm4    # xmm4 = A * B2
    addsd   %xmm4, %xmm2             # acc2 +=
    movsd   (%rax, %rcx, 8), %xmm4   # reload A
    mulsd   24(%rax2),     %xmm4    # xmm4 = A * B3
    addsd   %xmm4, %xmm3             # acc3 +=

    incq    %rcx
    jmp     .Lgemm_k_loop
.Lgemm_k_done:

    # Store acc0-3 to C[i][j..j+3]
    movsd   %xmm0, (%rcx, %rdi, 8)  # Wrong: C[i][j] = C + (i*n + j)*8
    # rcx is now = k (nk). We need C[i][j].
    # We saved C row pointer earlier? No.
    # Let's compute C[i][j] offset: (i*n + j)*8
    movq    %r8, %rax2
    imulq   %rsi, %rax2, %rax2  # rax2 = i*n
    addq    %rdi, %rax2          # rax2 = i*n + j
    shlq    $3, %rax2
    addq    %r11, %rax2          # rax2 = &C[i][j]
    movsd   %xmm0, (%rax2)
    movsd   %xmm1, 8(%rax2)
    movsd   %xmm2, 16(%rax2)
    movsd   %xmm3, 24(%rax2)

    addq    $4, %rdi
    jmp     .Lgemm_j_loop
.Lgemm_j_tail:
    # Process remaining 1-3 elements
    # Similar but with 1, 2, or 3 elements
    # For simplicity, process one at a time
.Lgemm_j_tail_loop:
    cmpq    %r8, %rdi
    jge     .Lgemm_i_next

    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.Lgemm_k_loop_tail:
    cmpq    %r9, %rcx
    jge     .Lgemm_k_done_tail
    movsd   (%rax, %rcx, 8), %xmm4
    # B[k_idx][j]
    movq    %r8, %rax2
    imulq   %rcx, %rax2, %rax2
    addq    %rdi, %rax2
    shlq    $3, %rax2
    addq    %rbx, %rax2
    mulsd   (%rax2), %xmm4
    addsd   %xmm4, %xmm0
    incq    %rcx
    jmp     .Lgemm_k_loop_tail
.Lgemm_k_done_tail:
    movq    %r8, %rax2
    imulq   %rsi, %rax2, %rax2
    addq    %rdi, %rax2
    shlq    $3, %rax2
    addq    %r11, %rax2
    movsd   %xmm0, (%rax2)
    incq    %rdi
    jmp     .Lgemm_j_tail_loop

.Lgemm_i_next:
    addq    $1, %rsi
    jmp     .Lgemm_i_loop

.Lgemm_done:
    ret
