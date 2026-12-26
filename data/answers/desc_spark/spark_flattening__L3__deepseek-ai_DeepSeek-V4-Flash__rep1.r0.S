/* spark_flattening.S */
.text
.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    # rdi = n
    # rsi = q
    # rdx = flat
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp               # align stack

    xor    %eax, %eax             # i = 0
    mov    %rdi, %r10             # n
    test   %r10, %r10
    jle    .L_return

.L_loop:
    # compute for i
    # cells involved: i-1, i, i+1  => j loop over j = i-1, i, i+1
    xor    %r8d, %r8d             # min = 1.0 (will be overwritten)
    mov    $0x3f800000, %r8d      # 1.0f
    cvtsi2sd %r8d, %xmm15         # infinity not needed; we'll use 1.0 as initial
    mov    $1, %r9d               # j offset -1,0,1 relative to i

    # j = i-1
    mov    %rax, %rcx
    sub    $1, %rcx               # j = i-1
    call   .L_cell_value
    movsd  %xmm0, %xmm14
    mov    %rax, %rcx
    # j = i
    call   .L_cell_value
    minsd  %xmm14, %xmm0
    movsd  %xmm0, %xmm14
    # j = i+1
    mov    %rax, %rcx
    add    $1, %rcx
    call   .L_cell_value
    minsd  %xmm14, %xmm0          # flat = min of three

    # store to flat[i]
    movsd  %xmm0, (%rdx,%rax,8)
    inc    %rax
    cmp    %r10, %rax
    jl     .L_loop

.L_return:
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

# Helper: computes value for cell j (rcx = j)
# Returns in xmm0
.L_cell_value:
    # Need pressure[j-1], pressure[j], pressure[j+1], pressure[j+2], pressure[j-2]
    # q layout: 7 doubles per cell, indices -3 .. n+2
    # pressure index = 4
    # cell j base = (j+3)*7
    # compute base addresses: q + 7*8*(j+3) + 8*4
    lea    (%rcx,%rcx,2), %r11    # j*3
    add    $9, %r11               # (j+3)*3
    shl    $4, %r11               # *16  => (j+3)*48 = 7*8*(j+3) ? careful: 7*8=56, but lea*3*16 = 48*(j+3)? Actually 3*16=48, we need 56*(j+3).
    # Better do exact: q + 7*8*(j+3) + 8*4
    mov    %rcx, %r12
    add    $3, %r12               # (j+3)
    imul   $56, %r12, %r12        # *7*8
    add    %rsi, %r12             # base address
    add    $32, %r12              # + pressure offset 4*8

    # compute d = |p[j+1] - p[j-1]|
    movsd  -16(%r12), %xmm0       # p[j-1]
    movsd  16(%r12), %xmm1        # p[j+1]
    subsd  %xmm0, %xmm1
    andpd  .L_abs_mask(%rip), %xmm1
    movsd  %xmm1, %xmm13          # d

    # compute beta = d / max(|p[j+2]-p[j-2]|, 1e-99)
    movsd  -32(%r12), %xmm0       # p[j-2]
    movsd  32(%r12), %xmm1        # p[j+2]
    subsd  %xmm0, %xmm1
    andpd  .L_abs_mask(%rip), %xmm1
    maxsd  .L_eps(%rip), %xmm1
    movapd %xmm13, %xmm0
    divsd  %xmm1, %xmm0           # beta
    movsd  %xmm0, %xmm12

    # compute z = d / (gamma * p[j])
    movsd  -8(%r12), %xmm0        # p[j]
    movsd  (%r12), %xmm1          # gamma? No, gamma is index 5, so offset 40 from base
    # Actually gamma is at offset 40 (index 5*8)
    movsd  8(%r12), %xmm2         # gamma?? Wait we need gamma from cell j: base+40
    # Let's fix:
    mov    %r12, %r13
    sub    $32, %r13              # back to base+0 (density)
    add    $40, %r13              # gamma offset (index5)
    movsd  (%r13), %xmm2          # gamma
    mulsd  %xmm0, %xmm2           # gamma * p[j]
    movapd %xmm13, %xmm0
    divsd  %xmm2, %xmm0           # z

    # now check velocity condition: vx[j+1] < vx[j-1] ?
    # vx index = 1 => offset 8
    # vx(j-1) = q[7*(j-1+3)+1] = base - 56 + 8
    # vx(j+1) = base + 56 + 8
    mov    %r12, %r14
    sub    $48, %r14              # base - 48 = base - (56-8) => actually need -56+8, simpler below
    mov    -48(%r12), %xmm3       # vx[j-1] : base - 48 = 7*8*(j-1) + 1*8? Let's compute: base = 7*8*(j+3)+4*8. vx(j-1) = 7*8*(j-1+3)+1*8 = 7*8*(j+2)+8 = base -56 +8 = base-48. yes.
    mov    64(%r12), %xmm4        # vx[j+1] = base+56+8 = base+64
    ucomisd %xmm3, %xmm4
    jae    .L_v_ge

    # vx[j+1] < vx[j-1] => compute two terms
    # term1 = (0.85 - beta) / (0.85 - 0.75) clamped 0..1
    movsd  .L_085(%rip), %xmm0
    subsd  %xmm12, %xmm0
    divsd  .L_010(%rip), %xmm0    # /(0.10)
    # clamp to [0,1]
    xorps  %xmm1, %xmm1
    maxsd  %xmm1, %xmm0
    movsd  .L_one(%rip), %xmm1
    minsd  %xmm1, %xmm0
    movsd  %xmm0, %xmm14

    # term2 = (0.75 - z) / (0.75 - 0.25), cap at 1 (i.e., min with 1 after computing, also clamp lower?)
    movsd  .L_075(%rip), %xmm0
    subsd  %xmm0, %xmm0           # 0.75 - z? we need z in xmm0? we have z in xmm0? careful
    # Actually after term1, xmm0 is free. We need z, which is currently in xmm? we stored z not saved.
    # Recompute z or save it earlier.
    # Let's just recompute z : we have d in xmm13, gamma*p in xmm2 already computed.
    movapd %xmm13, %xmm0
    divsd  %xmm2, %xmm0           # z again
    movsd  .L_075(%rip), %xmm1
    subsd  %xmm0, %xmm1           # 0.75 - z
    divsd  .L_050(%rip), %xmm1    # /0.5
    # cap at 1 (no lower clamp? spec says "capped at 1", so only upper bound)
    movsd  .L_one(%rip), %xmm2
    minsd  %xmm2, %xmm1
    # take max of term1 and term2
    maxsd  %xmm14, %xmm1
    movsd  %xmm1, %xmm0
    ret

.L_v_ge:
    # else value = 1.0
    movsd  .L_one(%rip), %xmm0
    ret

.section .rodata
.L_abs_mask:  .quad 0x7fffffffffffffff
.L_eps:       .double 1e-99
.L_085:       .double 0.85
.L_075:       .double 0.75
.L_010:       .double 0.10
.L_050:       .double 0.50
.L_one:       .double 1.0
