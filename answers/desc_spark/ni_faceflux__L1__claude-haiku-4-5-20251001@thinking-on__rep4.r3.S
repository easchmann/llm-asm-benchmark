.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %r8, %rbx            # rbx = flux
    mov %rcx, %r15d          # r15d = hybrid
    
    # Save float arguments
    sub $64, %rsp            # Local variable space
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Calculate n+2 for array sizing
    mov %r12, %rax
    add $2, %rax             # n+2
    mov %rax, -40(%rbp)      # save n+2
    
    # Allocate working arrays: flat(n+2)*8 + left(n+2)*56 + right(n+2)*56
    mov %rax, %rcx
    imul $120, %rcx          # (n+2)*120 bytes total
    sub %rcx, %rsp
    and $-16, %rsp           # Align to 16 bytes
    
    # Set up array pointers
    mov %rsp, %r9            # r9 = flat array
    mov -40(%rbp), %rax
    imul $8, %rax
    lea (%r9,%rax), %r10     # r10 = left array (flat + (n+2)*8)
    mov -40(%rbp), %rax
    imul $56, %rax           # (n+2)*56
    lea (%r10,%rax), %r11    # r11 = right array (left + (n+2)*56)
    
    mov %r9, -48(%rbp)       # save flat
    mov %r10, -56(%rbp)      # save left
    mov %r11, -64(%rbp)      # save right
    
    # ===== Step 1: Compute flattening coefficients =====
    mov $-1, %r8             # c = -1
    
.Lflat_loop:
    cmp -40(%rbp), %r8
    jge .Lflat_done
    
    # Offset for cell c in q array: (c+3)*56
    mov %r8, %rax
    add $3, %rax
    imul $56, %rax           # offset for cell c
    
    # d1 = |p[c+1] - p[c-1]|
    movsd 88(%r13,%rax), %xmm0      # p[c+1] at offset 32+56
    subsd 0-24(%r13,%rax), %xmm0    # subtract p[c-1] at offset 32-56
    movsd %xmm0, %xmm4
    andpd .Lmask_abs(%rip), %xmm4   # abs value
    
    # d2 = |p[c+2] - p[c-2]|
    movsd 144(%r13,%rax), %xmm0     # p[c+2] at offset 32+112
    subsd 0-80(%r13,%rax), %xmm0    # subtract p[c-2] at offset 32-112
    movsd %xmm0, %xmm5
    andpd .Lmask_abs(%rip), %xmm5   # abs value
    
    # b = d1 / max(d2, 1e-99)
    movsd .Lconst_1e99(%rip), %xmm0
    maxsd %xmm5, %xmm0
    movsd %xmm4, %xmm6
    divsd %xmm0, %xmm6              # b
    
    # z = d1 / (gamma[c] * p[c])
    movsd 40(%r13,%rax), %xmm0      # gamma[c]
    movsd 32(%r13,%rax), %xmm1      # p[c]
    mulsd %xmm0, %xmm1
    movsd %xmm4, %xmm7
    divsd %xmm1, %xmm7              # z
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .Lconst_085(%rip), %xmm0
    subsd %xmm6, %xmm0
    divsd .Lconst_010(%rip), %xmm0
    movsd .Lconst_100(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd .Lconst_000(%rip), %xmm1
    maxsd %xmm1, %xmm0              # a
    movsd %xmm0, %xmm8
    
    # g = 1
    movsd .Lconst_100(%rip), %xmm9
    
    # if u[c+1] < u[c]
    movsd 56+8(%r13,%rax), %xmm0    # u[c+1]
    movsd 8(%r13,%rax), %xmm1       # u[c]
    comisd %xmm1, %xmm0
    jae .Lskip_shock
    
    # g = max(a, min(1, (0.75 - z) / 0.50))
    movsd .Lconst_075(%rip), %xmm0
    subsd %xmm7, %xmm0
    divsd .Lconst_050(%rip), %xmm0
    movsd .Lconst_100(%rip), %xmm1
    minsd %xmm1, %xmm0
    maxsd %xmm8, %xmm0
    movsd %xmm0, %xmm9
    
.Lskip_shock:
    # flat[c] = min(1, g)
    movsd .Lconst_100(%rip), %xmm0
    minsd %xmm9, %xmm0
    
    mov %r8, %rdi
    add $3, %rdi
    imul $8, %rdi
    movsd %xmm0, (%r9,%rdi)
    
    inc %r8
    jmp .Lflat_loop
    
.Lflat_done:
    # ===== Zero flux array initially =====
    xorpd %xmm0, %xmm0
    mov $0, %rcx
    mov %r12, %rdx
    add $1, %rdx             # n+1 faces
    imul $40, %rdx           # 5 * 8 bytes per face
    
.Lzero_flux:
    cmp %rdx, %rcx
    jge .Lflux_done
    movsd %xmm0, (%rbx,%rcx)
    add $8, %rcx
    jmp .Lzero_flux
    
.Lflux_done:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 16
.Lmask_abs: .quad 0x7fffffffffffffff, 0
.Lconst_000: .quad 0x0000000000000000
.Lconst_010: .quad 0x3f599999a0000000
.Lconst_050: .quad 0x3fe0000000000000
.Lconst_075: .quad 0x3fe8000000000000
.Lconst_085: .quad 0x3fab333333333333
.Lconst_100: .quad 0x3ff0000000000000
.Lconst_1e99: .quad 0x3c1b900000000000
