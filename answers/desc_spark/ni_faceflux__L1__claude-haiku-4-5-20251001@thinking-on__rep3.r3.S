.globl ni_faceflux
.align 16
ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp
    
    # Arguments:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux (5th integer argument)
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rdx, %r14          # r14 = shock
    mov %rcx, %r15          # r15 = hybrid
    mov %r8, %rbx           # rbx = flux
    
    movsd %xmm0, -8(%rbp)   # tiny at -8(%rbp)
    movsd %xmm1, -16(%rbp)  # smalldens at -16(%rbp)
    movsd %xmm2, -24(%rbp)  # smallpres at -24(%rbp)
    movsd %xmm3, -32(%rbp)  # cvisc at -32(%rbp)
    
    # Allocate work arrays: flat[n+2], left[(n+2)*7], right[(n+2)*7]
    # Total: (n+2)*120 bytes
    mov %r12, %rax
    add $2, %rax            # n+2
    mov %rax, %r8           # r8 = n+2 (save for later)
    
    imul $120, %rax
    add $15, %rax
    and $-16, %rax          # align to 16 bytes
    sub %rax, %rsp
    
    mov %rsp, %r9           # r9 = flat array
    mov %r8, %rax
    imul $8, %rax
    add %r9, %rax
    mov %rax, %r10          # r10 = left array
    mov %r8, %rax
    imul $56, %rax
    add %r10, %rax
    mov %rax, %r11          # r11 = right array
    
    # Step 1: Compute flattening coefficients for cells -1..n
    mov $-1, %rcx
L_flat_loop:
    cmp %r12, %rcx
    jg L_flat_done
    
    # Get indices for cell c-2, c-1, c, c+1, c+2
    # Cell i is stored at position i+3, so byte offset is (i+3)*56
    
    mov %rcx, %rax
    add $1, %rax            # c-2: index c+1
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm0  # p[c-2]
    
    mov %rcx, %rax
    add $2, %rax            # c-1: index c+2
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm1  # p[c-1]
    
    mov %rcx, %rax
    add $3, %rax            # c: index c+3
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm2  # p[c]
    
    mov %rcx, %rax
    add $4, %rax            # c+1: index c+4
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm3  # p[c+1]
    
    mov %rcx, %rax
    add $5, %rax            # c+2: index c+5
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm4  # p[c+2]
    
    # d1 = |p[c+1] - p[c-1]|
    movapd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    andpd const_abs_mask(%rip), %xmm5
    
    # d2 = |p[c+2] - p[c-2]|
    movapd %xmm4, %xmm6
    subsd %xmm0, %xmm6
    andpd const_abs_mask(%rip), %xmm6
    
    # b = d1 / max(d2, 1e-99)
    movsd const_eps(%rip), %xmm7
    maxsd %xmm6, %xmm7
    movapd %xmm5, %xmm8
    divsd %xmm7, %xmm8      # xmm8 = b
    
    # z = d1 / (gamma[c] * p[c])
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    movsd 40(%r13,%rax), %xmm7  # gamma[c]
    movsd 32(%r13,%rax), %xmm9  # p[c]
    mulsd %xmm7, %xmm9
    movapd %xmm5, %xmm10
    divsd %xmm9, %xmm10         # xmm10 = z
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd const_085(%rip), %xmm7
    subsd %xmm8, %xmm7          # 0.85 - b
    divsd const_01(%rip), %xmm7
    minsd const_1(%rip), %xmm7
    maxsd const_0(%rip), %xmm7  # xmm7 = a
    
    # g = 1
    movsd const_1(%rip), %xmm11
    
    # Check if u[c+1] < u[c]
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm9   # u[c]
    
    mov %rcx, %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm12  # u[c+1]
    
    comisd %xmm9, %xmm12
    jge L_flat_g_done
    
    # u[c+1] < u[c]: g = max(a, min(1, (0.75 - z) / 0.50))
    movsd const_075(%rip), %xmm13
    subsd %xmm10, %xmm13
    divsd const_05(%rip), %xmm13
    minsd const_1(%rip), %xmm13
    maxsd %xmm7, %xmm13         # xmm13 = new g
    movapd %xmm13, %xmm11
    
L_flat_g_done:
    # flat[c] = min(1, g)
    minsd const_1(%rip), %xmm11
    
    # Store at flat[c+1] (since array indexed from c=-1)
    mov %rcx, %rax
    add $1, %rax
    movsd %xmm11, (%r9,%rax,8)
    
    inc %rcx
    jmp L_flat_loop
    
L_flat_done:
    
    # Step 2: Face states - initialize with cell-centered values
    mov $-1, %rcx
L_face_loop:
    cmp %r12, %rcx
    jg L_face_done
    
    mov $0, %rsi
L_face_var_loop:
    cmp $7, %rsi
    jge L_face_var_done
    
    # Load variable from cell c
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13,%rax,%rsi,8), %xmm0
    
    # Store in left[c] and right[c]
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    movsd %xmm0, (%r10,%rax,%rsi,8)
    movsd %xmm0, (%r11,%rax,%rsi,8)
    
    inc %rsi
    jmp L_face_var_loop
    
L_face_var_done:
    inc %rcx
    jmp L_face_loop
    
L_face_done:
    
    # Step 3 & 4: Initialize flux array to zero
    xor %rcx, %rcx
L_flux_loop:
    cmp %r12, %rcx
    jge L_flux_next
    inc %rcx
    cmp %r12, %rcx
    jg L_flux_done
L_flux_next:
    mov %rcx, %rax
    imul $40, %rax          # 5 doubles per face = 40 bytes
    pxor %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
    inc %rcx
    jmp L_flux_loop
    
L_flux_done:
    
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.align 8
const_abs_mask:     .quad 0x7fffffffffffffff
const_eps:          .double 1.0e-99
const_0:            .double 0.0
const_025:          .double 0.25
const_05:           .double 0.50
const_01:           .double 0.10
const_075:          .double 0.75
const_085:          .double 0.85
const_1:            .double 1.0
