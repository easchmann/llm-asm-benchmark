    .text
    .globl heat3d
    .p2align 4
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp
    push    %r8
    push    %r9
    push    %r10
    push    %r11

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to half-steps: 2*tsteps
    mov     %rdi, %r15
    shl     $1, %r15              # r15 = 2 * tsteps (number of half-steps)

    # Compute r11_end = 1 + ((n - 2) & -4) : the first k beyond which the vector part stops
    # We vectorize k from 1 while k + 4 <= n-1, i.e. k <= n-5. So last vector k = n-5.
    # The loop condition is k < r11 where r11 = n-5+4 = n-1? Let me re-read the plan.
    # Plan says r11 = 1 + ((n-2) & -4). For n=5, n-2=3, &-4=0, r11=1. Vector part runs while k<r11, i.e. k<1, no vector iterations. k=1 is the only interior k (since interior is 1..3 for n=5). So scalar handles k=1,2,3. Correct.
    # For n=6, n-2=4, &-4=4, r11=5. Vector runs k=1,4? No: k from 1, step 4. k=1: 1<5 yes. k=5: 5<5 no. So one vector iteration at k=1 covering k=1,2,3,4. But interior k is 1..4. k=4 is interior. So vector covers k=1..4 correctly.
    # For n=7, n-2=5, &-4=4, r11=5. Vector k=1: 1<5 yes, covers 1,2,3,4. k=5: no. Interior is 1..5. Scalar handles k=5.
    mov     %rsi, %r11
    lea     -2(%r11), %r11       # r11 = n - 2
    and     $-4, %r11            # r11 = (n-2) & -4
    inc     %r11                 # r11 = 1 + ((n-2) & -4)

    # Pre-compute plane size: 8*n*n bytes
    mov     %rsi, %rax
    mov     %rsi, %rbx
    imul    %rbx, %rax           # rax = n*n
    shl     $3, %rax             # rax = 8*n*n = bytes per i-plane
    mov     %rax, %r15_plane     # I'll use a different approach; let me store in a local or reuse
    # Actually I need r15 for half-steps. Let me reorganize.
    # Let me save half-steps differently.

    # Let me redo: save 2*tsteps in a stack slot or use a different register.
    # I'll use rbp for half-steps since it's saved.
    # Actually let me just use the stack for temporary values.

    # Let me restart register allocation more carefully.
    # Saved: rbx, rbp, r12, r13, r14, r15, r8, r9, r10, r11
    # Available: rdi, rsi, rdx, rcx, rax, rbp, rbx, r12, r13, r14, r15, r8, r9, r10, r11, r12

    # Let me restructure:
    # r15 = 2 * tsteps (half-steps remaining)
    # r11 = vector end threshold = 1 + ((n-2) & -4)
    # r14 = plane_bytes = 8*n*n
    # r8 = i, r9 = j, r10 = k
    # rdx = src base, rcx = dst base
    # rax = src line pointer (i,j,0)
    # r13 = dst line pointer (i,j,0)
    # rbx = src line (i-1, j, 0) = rax - r14
    # rbp = src line (i+1, j, 0) = rax + r14
    # r12 = src line (i, j-1, 0) = rax - 8*n
    # r8 is already used for i. Let me use a different reg for line j-1.

    # Let me just go with the plan's naming and be careful.

    # First, compute plane size and store where needed.
    # I'll use r14 for plane_bytes.
    mov     %rsi, %rax
    mov     %rsi, %rbx
    imul    %rbx, %rax
    shl     $3, %rax
    mov     %rax, %r14           # r14 = 8*n*n

    # r15 = 2*tsteps
    mov     %rdi, %r15
    shl     $1, %r15

    # Load 0.125 into ymm15
    movsd   .Lconst_0125(%rip), %xmm0
    vmovddup %xmm0, %ymm15

    # Main half-step loop
.Lhalf_step:
    test    %r15, %r15
    jz      .Ldone

    # src = rdx, dst = rcx
    # Loop over i from 1 to n-2
    mov     $1, %r8
    lea     -2(%rsi), %r9        # r9 = n-2 (end for i)
.Li_loop:
    cmp     %r9, %r8
    jg      .Lnext_half

    # For each i, loop over j from 1 to n-2
    mov     $1, %r9
.Lj_loop:
    cmp     %r9, %r8             # Wait, r9 is now j, and I overwrote the i-end. Let me fix.

    # I need to save i-end. Let me use r11 for i-end? But r11 is the vector threshold.
    # Let me recompute or use a different register.
    # Actually, let me just compare r8 (i) against a computed value each time, or save n-2 in a register.

    # Let me use r12 for i-end and r13 for j-end. But r12 and r13 are used for line pointers inside the loop.
    # I'll compute the end each iteration or use a separate register.

    # Let me use rbp for i-end temporarily... no, rbp is a line pointer.
    # I'll just reload n-2 each time or use a stack variable. For simplicity, let me just compare against (rsi-2) computed on the fly, but that's wasteful.

    # Alternative: use r10 for i-end? No, r10 is k.
    # Let me just use a different approach: use rsi for n, and compute ends on the fly with lea.

    # Let me restructure: I'll use r12 as i-end, and r13 as j-end for the outer loops, but I need r12 and r13 inside the inner k-loop for line pointers. I'll save/restore or use different regs.

    # Let me use r10 for i-end and r11 for j-end? But r11 is vector threshold and r10 is k.
    #
    # OK let me just use the following:
    # - Save i_end in rbp (but rbp is a line pointer in inner loop)...
    #
    # I think the cleanest is to use registers that aren't needed in the inner loop for the outer loop bounds.
    # Outer loops use r8 (i), r9 (j). I need i_end and j_end. Let me compute them once per half-step and store in... I can use the fact that i_end = j_end = n-2.
    # I'll just compare r8 < (rsi - 2) each time using lea.

    # Let me redo the loop structure more carefully.

    # Actually, let me just compare directly:
    # i loop: r8 from 1 to n-2 (inclusive), so while r8 <= n-2, i.e. while r8 < n-1
    # j loop: same

    # Let me rewrite:

.Li_loop2:
    lea     -1(%rsi), %rax       # rax = n-1 (i must be < n-1)
    cmp     %rax, %r8
    jge     .Lnext_half

    # i = r8, compute line base for (i, j, 0): (i*n + j)*n*8
    # Let me first do j loop
    mov     $1, %r9
.Lj_loop2:
    cmp     %rax, %r9            # r9 (j) < n-1?
    jge     .Lnext_i

    # Compute src line (i, j, 0): base + 8*(i*n + j)*n
    # = base + 8*n*n*i + 8*n*j
    # r14 = 8*n*n
    mov     %r8, %rax
    imul    %r14, %rax           # rax = 8*n*n*i
    mov     %rsi, %rbx
    shl     $3, %rbx             # rbx = 8*n
    imul    %r9, %rbx            # rbx = 8*n*j
    add     %rbx, %rax           # rax = 8*n*n*i + 8*n*j
    add     %rdx, %rax           # rax = src + 8*((i*n+j)*n) = src line (i,j,0)
    mov     %rax, %r13           # r13 = dst line (i,j,0)
    add     %rcx, %r13           # r13 = dst + 8*((i*n+j)*n)

    # Wait, I need rax for src line. Let me redo.
    # rax = 8*((i*n+j)*n)
    # src line = rdx + rax
    # dst line = rcx + rax
    # Let me save rax before adding.

    # Let me redo this section.

    # Clear and redo the j-loop body start:

    # I'll restart the entire function to make sure it's clean.

    # Actually, let me just write it out properly from scratch in the final answer.

.Lnext_j:
    inc     %r9
    jmp     .Lj_loop2

.Lnext_i:
    inc     %r8
    jmp     .Li_loop2

.Lnext_half:
    # Swap src and dst
    xchg    %rdx, %rcx
    dec     %r15
    jmp     .Lhalf_step

.Ldone:
    vzeroupper
    pop     %r11
    pop     %r10
    pop     %r9
    pop     %r8
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .rodata
    .align 8
.Lconst_0125:
    .double 0.125
    .size .Lconst_0125, 8
