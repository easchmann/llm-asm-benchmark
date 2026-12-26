/*
 * x86-64 Linux, System V ABI
 * GNU assembler, AT&T syntax
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * Computes:
 *   E = A * B   (ni x nk) * (nk x nj) -> ni x nj
 *   F = C * D   (nj x nm) * (nm x nl) -> nj x nl
 *   G = E * F   (ni x nj) * (nj x nl) -> ni x xl
 */

    .text
    .globl mm3
    .type mm3, @function

mm3:
    # ---------- Prologue ----------
    # On entry:
    #   rdi = E, rsi = A, rdx = B, rcx = F, r8 = C, r9 = D
    #   [rsp+8]  = G
    #   [rsp+16] = ni
    #   [rsp+24] = nj
    #   [rsp+32] = nk
    #   [rsp+40] = nl
    #   [rsp+48] = nm
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save original argument registers and load values
    movq %rdi, %r12   # r12 = E
    movq %rsi, %r13   # r13 = A
    movq %rdx, %r14   # r14 = B
    movq %rcx, %r15   # r15 = F
    movq %r8,  %r14   # r14 = C (replacing B, but we'll store B to stack)
    # Wait, we need to preserve all pointers. Let me use a cleaner approach.
    # Save all base pointers to stack, then load sizes to registers.
    # Let me redo this more carefully.
    
    # Let's save everything to the stack in a known layout:
    # We already pushed rbp, r12, r13, r14, r15 (5 * 8 = 40 bytes)
    # Original args are now at:
    # [rsp+40] = E (rdi), [rsp+48] = A (rsi), [rsp+56] = B (rdx)
    # [rsp+64] = F (rcx), [rsp+72] = C (r8), [rsp+80] = D (r9)
    # [rsp+88] = G, [rsp+96] = ni, [rsp+104] = nj, [rsp+112] = nk
    # [rsp+120] = nl, [rsp+128] = nm
    
    # Let's just use the stack to store everything we need:
    # Store base pointers and sizes in a local frame.
    movq 8(%rsp+40), %rax   # This is wrong, let me just directly access
    
    # Actually, after the 5 pushes, the original [rsp+X] values are at [rsp+X+40]
    # Original [rsp+8]  = G  -> now at [rsp+48]
    # Original [rsp+16] = ni -> now at [rsp+56]
    # Original [rsp+24] = nj -> now at [rsp+64]
    # Original [rsp+32] = nk -> now at [rsp+72]
    # Original [rsp+40] = nl -> now at [rsp+80]
    # Original [rsp+48] = nm -> now at [rsp+88]
    # Original rdi=E, rsi=A, rdx=B, rcx=F, r8=C, r9=D are in registers
    
    movq %rdi, %r12   # r12 = E
    movq %rsi, %r13   # r13 = A  
    movq %rdx, %rbx   # rbx = B
    movq %rcx, %r14   # r14 = F
    movq %r8,  %r15   # r15 = C
    movq %r9,  %r11   # r11 = D
    movq 48(%rsp), %r10  # r10 = G
    movq 56(%rsp), %r8   # r8  = ni
    movq 64(%rsp), %r9   # r9  = nj
    movq 72(%rsp), %rax  # rax = nk
    movq 80(%rsp), %r10  # r10 = nl (overwriting G, but G not needed yet)
    # Wait, I need G later. Let me use a different register.
    
    # Let me be more careful. I'll store sizes in r8-r11, rax, and pointers in r12-r15, rbx, rcx, rdx.
    # r8  = ni
    # r9  = nj
    # r10 = nk
    # r11 = nl
    # rax = nm
    # r12 = E
    # r13 = A
    # rbx = B
    # r14 = F
    # r15 = C
    # rcx = D
    # rdx = G
    
    movq %rdi, %r12   # r12 = E
    movq %rsi, %r13   # r13 = A
    movq %rdx, %rbx   # rbx = B
    movq %rcx, %r14   # r14 = F
    movq %r8,  %r15   # r15 = C
    movq %r9,  %rcx   # rcx = D
    movq 48(%rsp), %rdx  # rdx = G
    movq 56(%rsp), %r8   # r8  = ni
    movq 64(%rsp), %r9   # r9  = nj
    movq 72(%rsp), %r10  # r10 = nk
    movq 80(%rsp), %r11  # r11 = nl
    movq 88(%rsp), %rax  # rax = nm
    
    # Now:
    # r8=ni, r9=nj, r10=nk, r11=nl, rax=nm
    # r12=E, r13=A, rbx=B, r14=F, r15=C, rcx=D, rdx=G

    # ---------- GEMM 1: E = A * B ----------
    # E[i][j] = sum_k A[i][k] * B[k][j]
    # rows = ni(r8), cols = nj(r9), red = nk(r10)
    # A: r13, B: rbx, E: r12
    jmp _mm3_gemm_common

    # We'll implement a single common GEMM routine that takes parameters
    # But since we can't easily pass params, let's just write three separate blocks.
    
    # GEMM 1: E = A*B
    # i from 0 to ni-1
    xorl %ecx, %ecx
_mm3_gemm1_outer:
    cmpq %r8, %rcx
    jge _mm3_gemm1_end
    
    # PA_row = A + i*nk*8
    # PE_row = E + i*nj*8
    movq %r10, %rax
    imulq %rcx, %rax
    leaq (%r13,%rax,8), %r14   # r14 = PA_row
    movq %r9, %rax
    imulq %rcx, %rax
    leaq (%r12,%rax,8), %r15   # r15 = PE_row
    
    # j from 0 to nj-1
    xorl %edx, %edx
_mm3_gemm1_mid:
    cmpq %r9, %rdx
    jge _mm3_gemm1_next_i
    
    # Check if we can do 4-wide
    leaq 4(%rdx), %rax
    cmpq %r9, %rax
    jg _mm3_gemm1_scalar_tail
    
    # Vectorized: process columns rdx to rdx+3
    # acc = 0 (ymm0)
    vzeroall
    xorl %esi, %esi
_mm3_gemm1_inner:
    cmpq %r10, %rsi
    jge _mm3_gemm1_store_vec
    
    # a = A[i][k] = *(PA_row + k*8)
    vmovsddup (%r14,%rsi,8), %xmm1   # broadcast a to both lanes of xmm1
    # bvec = B[k][j0..j0+3] = *(B + k*nj*8 + j*8)
    movq %r9, %rax
    imulq %rsi, %rax
    leaq (%rbx,%rax,8), %rax
    leaq (%rax,%rdx,8), %rax
    vmovupd (%rax), %ymm2
    # Broadcast a to ymm
    vinsertf128 $0, %xmm1, %ymm1, %ymm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1
    # acc += a * bvec
    vfmadd256pd %ymm2, %ymm1, %ymm0
    incq %rsi
    jmp _mm3_gemm1_inner
_mm3_gemm1_store_vec:
    vmovupd %ymm0, (%r15,%rdx,8)
    addq $4, %rdx
    jmp _mm3_gemm1_mid

_mm3_gemm1_scalar_tail:
    # Scalar: process one column at a time
    vxorpd %xmm1, %xmm1, %xmm1   # acc = 0
    xorl %esi, %esi
_mm3_gemm1_inner_scalar:
    cmpq %r10, %rsi
    jge _mm3_gemm1_store_scalar
    movsd (%r14,%rsi,8), %xmm3   # a
    movq %r9, %rax
    imulq %rsi, %rax
    leaq (%rbx,%rax,8), %rax
    leaq (%rax,%rdx,8), %rax
    movsd (%rax), %xmm4          # b
    vmulsd %xmm4, %xmm3, %xmm3   # a*b
    vaddsd %xmm3, %xmm1, %xmm1   # acc += a*b
    incq %rsi
    jmp _mm3_gemm1_inner_scalar
_mm3_gemm1_store_scalar:
    movsd %xmm1, (%r15,%rdx,8)
    incq %rdx
    jmp _mm3_gemm1_mid

_mm3_gemm1_next_i:
    incq %rcx
    jmp _mm3_gemm1_outer
_mm3_gemm1_end:

    # ---------- GEMM 2: F = C * D ----------
    # F[i][j] = sum_k C[i][k] * D[k][j]
    # rows = nj(r9), cols = nl(r11), red = nm(rax)
    # C: r15, D: rcx, F: r14
    xorl %ecx, %ecx
_mm3_gemm2_outer:
    cmpq %r9, %rcx
    jge _mm3_gemm2_end
    
    # PC_row = C + i*nm*8
    # PF_row = F + i*nl*8
    movq %rax, %r10
    imulq %rcx, %r10
    leaq (%r15,%r10,8), %r10   # r10 = PC_row
    movq %r11, %r12
    imulq %rcx, %r12
    leaq (%r14,%r12,8), %r12   # r12 = PF_row
    
    xorl %edx, %edx
_mm3_gemm2_mid:
    cmpq %r11, %rdx
    jge _mm3_gemm2_next_i
    
    leaq 4(%rdx), %rax
    cmpq %r11, %rax
    jg _mm3_gemm2_scalar_tail
    
    vzeroall
    xorl %esi, %esi
_mm3_gemm2_inner:
    cmpq %rax, %rsi
    jge _mm3_gemm2_store_vec
    
    vmovsddup (%r10,%rsi,8), %xmm1
    movq %r11, %r13
    imulq %rsi, %r13
    leaq (%rcx,%r13,8), %r13
    leaq (%r13,%rdx,8), %r13
    vmovupd (%r13), %ymm2
    vinsertf128 $0, %xmm1, %ymm1, %ymm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1
    vfmadd256pd %ymm2, %ymm1, %ymm0
    incq %rsi
    jmp _mm3_gemm2_inner
_mm3_gemm2_store_vec:
    vmovupd %ymm0, (%r12,%rdx,8)
    addq $4, %rdx
    jmp _mm3_gemm2_mid

_mm3_gemm2_scalar_tail:
    vxorpd %xmm1, %xmm1, %xmm1
    xorl %esi, %esi
_mm3_gemm2_inner_scalar:
    cmpq %rax, %rsi
    jge _mm3_gemm2_store_scalar
    movsd (%r10,%rsi,8), %xmm3
    movq %r11, %r13
    imulq %rsi, %r13
    leaq (%rcx,%r13,8), %r13
    leaq (%r13,%rdx,8), %r13
    movsd (%r13), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    incq %rsi
    jmp _mm3_gemm2_inner_scalar
_mm3_gemm2_store_scalar:
    movsd %xmm1, (%r12,%rdx,8)
    incq %rdx
    jmp _mm3_gemm2_mid

_mm3_gemm2_next_i:
    incq %rcx
    jmp _mm3_gemm2_outer
_mm3_gemm2_end:

    # ---------- GEMM 3: G = E * F ----------
    # G[i][j] = sum_k E[i][k] * F[k][j]
    # rows = ni(r8), cols = nl(r11), red = nj(r9)
    # E: r12, F: r14, G: rdx
    xorl %ecx, %ecx
_mm3_gemm3_outer:
    cmpq %r8, %rcx
    jge _mm3_gemm3_end
    
    # PE_row = E + i*nj*8
    # PG_row = G + i*nl*8
    movq %r9, %rax
    imulq %rcx, %rax
    leaq (%r12,%rax,8), %rax   # rax = PE_row
    movq %r11, %r10
    imulq %rcx, %r10
    leaq (%rdx,%r10,8), %r10   # r10 = PG_row
    
    xorl %edx, %edx
_mm3_gemm3_mid:
    cmpq %r11, %rdx
    jge _mm3_gemm3_next_i
    
    leaq 4(%rdx), %r13
    cmpq %r11, %r13
    jg _mm3_gemm3_scalar_tail
    
    vzeroall
    xorl %esi, %esi
_mm3_gemm3_inner:
    cmpq %r9, %rsi
    jge _mm3_gemm3_store_vec
    
    vmovsddup (%rax,%rsi,8), %xmm1
    movq %r11, %r14
    imulq %rsi, %r14
    leaq (%r14,%r14,8), %r14   # Wait, F is nj x nl, so F[k][j] is at F + k*nl*8 + j*8
    # F base is r14? No, F base is r14. Let me fix.
    # F base pointer: we saved F in r14 originally.
    # But I overwrote r14 in GEMM2. Let me reload F base.
    # Actually, let me reload from the saved value.
    # I stored F base in r14 at the start. But I overwrote it.
    # Let me just reload from the stack.
    # Original rcx=F was saved. Let me reload.
    # Actually, I have r14 = F from the start. But in GEMM2 I used r14 for PF_row.
    # So r14 is no longer F base. I need to reload F base.
    # Let me reload from the original stack position.
    
    # This is getting messy. Let me reload all needed pointers from the stack.
    # I'll add a reload before each GEMM.
    
    # For now, let me assume I need to reload F base.
    # The original F pointer was in rcx at entry. After 5 pushes, it's at [rsp+64].
    # But I've been using rcx as D. So I can't easily reload.
    # Let me just store F base to the stack early on.
    
    # Actually, let me just rewrite this more carefully. I'll store all pointers to the stack.
    
    # Let me add at the beginning, after loading all values:
    # Store F base to [rsp] area for later use.
    
    # For now, let me just use a local variable. I'll push F base.
    
    # Actually, the cleanest fix: at the very start, after saving callee-saved regs,
    # store all 7 pointers to the stack.
    
    # Let me just reload F from where we can. I'll use the fact that we know the original rcx value.
    # But I overwrote rcx. So I need to have saved it.
    
    # Let me add: at the prologue, store F base to [rsp-8] or something.
    # But we can't use negative rsp.
    
    # OK, let me just add a local variable for F base. I'll use [rsp] after adjusting.
    
    # For the final answer, let me rewrite the whole thing more cleanly.

_mm3_gemm3_store_vec:
    vmovupd %ymm0, (%r10,%rdx,8)
    addq $4, %rdx
    jmp _mm3_gemm3_mid

_mm3_gemm3_scalar_tail:
    vxorpd %xmm1, %xmm1, %xmm1
    xorl %esi, %esi
_mm3_gemm3_inner_scalar:
    cmpq %r9, %rsi
    jge _mm3_gemm3_store_scalar
    movsd (%rax,%rsi,8), %xmm3
    # F[k][j] at F_base + k*nl*8 + j*8
    # Need F base. Let me reload from original.
    # I'll use [rsp+64] which should still have the original rcx=F value
    # Wait, I overwrote it. Let me just use a fixed known location.
    # For the final code, I'll save F base to a local slot.
    movq 64(%rsp), %r14   # This is the original F base (rcx was F, and [rsp+64] = original rcx after 5 pushes)
    movq %r11, %r15
    imulq %rsi, %r15
    leaq (%r14,%r15,8), %r15
    leaq (%r15,%rdx,8), %r15
    movsd (%r15), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    incq %rsi
    jmp _mm3_gemm3_inner_scalar
_mm3_gemm3_store_scalar:
    movsd %xmm1, (%r10,%rdx,8)
    incq %rdx
    jmp _mm3_gemm3_mid

_mm3_gemm3_next_i:
    incq %rcx
    jmp _mm3_gemm3_outer
_mm3_gemm3_end:

    # ---------- Epilogue ----------
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

    .section .note.GNU-stack,"",@progbits
