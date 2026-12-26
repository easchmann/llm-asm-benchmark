# ni_flattening - compute flattening coefficients for n cells
# System V x86-64 calling convention:
#   rdi = n
#   rsi = q
#   rdx = flat

.text
.globl ni_flattening
.type ni_flattening, @function

# Constants
.align 8
.Lc_1e99:
    .double 1e-99
.Lc_085:
    .double 0.85
.Lc_010:
    .double 0.10
.Lc_075:
    .double 0.75
.Lc_050:
    .double 0.50
.Lc_1:
    .double 1.0
.Lc_0:
    .double 0.0
.Lneg_mask:
    .double 0x8000000000000000

ni_flattening:
    pushq %r12
    pushq %r13
    pushq %r14

    movq  %rdi, %r12   # r12 = n
    movq  %rsi, %r13   # r13 = q
    movq  %rdx, %r14   # r14 = flat

    # Loop counter
    movq  $0, %rcx

.Lloop:
    cmpq  %rcx, %r12
    jge   .Ldone

    # Compute base address for cell i in q:
    # cell index in q is i + 2
    # offset = 7 * (i + 2) * 8 = 56 * i + 112
    # So q + 112 + 56*i is the start of cell i (density at offset 0 from here)
    # Let's compute: base = q + (i+2)*56
    # We'll use rax as a temporary

    movq  %rcx, %rax
    leaq  2(%rax)          # i + 2
    imulq $56, %rax        # (i+2) * 56
    addq  %r13, %rax       # rax = q + (i+2)*56, this is the start of cell i's data

    # Now load values. Cell i data layout:
    # offset 0: density
    # offset 8: x-velocity
    # offset 16: y-velocity
    # offset 24: z-velocity
    # offset 32: pressure
    # offset 40: gamma
    # offset 48: internal energy

    # We need:
    # p(i-1): cell (i-1) in q is at index (i-1)+2 = i+1, offset (i+1)*56 from q
    #   So p(i-1) is at q + (i+1)*56 + 32
    # p(i+1): cell (i+1) in q is at index (i+1)+2 = i+3, offset (i+3)*56 from q
    #   So p(i+1) is at q + (i+3)*56 + 32
    # p(i-2): cell (i-2) in q is at index (i-2)+2 = i, offset i*56 from q
    #   So p(i-2) is at q + i*56 + 32
    # p(i+2): cell (i+2) in q is at index (i+2)+2 = i+4, offset (i+4)*56 from q
    #   So p(i+2) is at q + (i+4)*56 + 32
    # p(i): at rax + 32
    # gamma(i): at rax + 40
    # xvel(i): at rax + 8
    # xvel(i+1): cell (i+1) is at q + (i+3)*56, xvel at offset 8, so q + (i+3)*56 + 8

    # Let's compute all needed addresses:
    # base_i = q + (i+2)*56  [already in rax]
    # We'll compute other bases using rax

    # Save rax (base for cell i)
    movq %rax, %rbx       # rbx = q + (i+2)*56

    # p(i-1): q + (i+1)*56 + 32 = q + (i+2)*56 - 56 + 32 = rbx - 24
    movsd -24(%rbx), %xmm0

    # p(i+1): q + (i+3)*56 + 32 = q + (i+2)*56 + 56 + 32 = rbx + 88
    movsd 88(%rbx), %xmm1

    # p(i-2): q + i*56 + 32 = q + (i+2)*56 - 112 + 32 = rbx - 80
    movsd -80(%rbx), %xmm2

    # p(i+2): q + (i+4)*56 + 32 = q + (i+2)*56 + 112 + 32 = rbx + 144
    movsd 144(%rbx), %xmm3

    # p(i): rbx + 32
    movsd 32(%rbx), %xmm4

    # gamma(i): rbx + 40
    movsd 40(%rbx), %xmm5

    # xvel(i): rbx + 8
    movsd 8(%rbx), %xmm6

    # xvel(i+1): q + (i+3)*56 + 8 = q + (i+2)*56 + 56 + 8 = rbx + 64
    movsd 64(%rbx), %xmm7

    # d = |p(i+1) - p(i-1)|
    movsd %xmm1, %xmm8
    subsd %xmm0, %xmm8       # xmm8 = p(i+1) - p(i-1)
    # Take absolute value
    comisd %xmm8, %xmm8
    jnl   .Ld_nonneg
    movsd .Lneg_mask(%rip), %xmm9
    xorpd %xmm9, %xmm8
.Ld_nonneg:
    movsd %xmm8, %xmm9        # xmm9 = d

    # diff2 = |p(i+2) - p(i-2)|
    movsd %xmm3, %xmm8
    subsd %xmm2, %xmm8       # xmm8 = p(i+2) - p(i-2)
    comisd %xmm8, %xmm8
    jnl   .Ldiff2_nonneg
    movsd .Lneg_mask(%rip), %xmm10
    xorpd %xmm10, %xmm8
.Ldiff2_nonneg:
    movsd %xmm8, %xmm10       # xmm10 = diff2

    # min_diff = max(diff2, 1e-99)
    movsd .Lc_1e99(%rip), %xmm11
    comisd %xmm11, %xmm10
    jge   .Luse_diff2
    movsd %xmm11, %xmm10     # use 1e-99
.Luse_diff2:
    # xmm10 = min_diff

    # b = d / min_diff
    movsd %xmm9, %xmm8
    divsd %xmm10, %xmm8      # xmm8 = b

    # gamma_p = gamma * p(i)
    movsd %xmm5, %xmm10
    mulsd %xmm4, %xmm10      # xmm10 = gamma * p(i)

    # z = d / (gamma * p(i))
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11     # xmm11 = z

    # Compare xvel(i+1) < xvel(i)
    # xmm6 = xvel(i), xmm7 = xvel(i+1)
    comisd %xmm6, %xmm7      # compare xmm7 (xvel(i+1)) with xmm6 (xvel(i))
    # After comisd src, dst: sets flags based on dst - src, i.e., xvel(i) - xvel(i+1)
    # We want xvel(i+1) < xvel(i), which is xvel(i) > xvel(i+1)
    # jg jumps if above (xvel(i) > xvel(i+1))
    jg    .Lvel_less

    # xvel(i+1) >= xvel(i): result = 1
    movsd .Lc_1(%rip), %xmm12
    jmp   .Lstore_result

.Lvel_less:
    # xvel(i+1) < xvel(i): compute flattening

    # a = clamp((0.85 - b) / 0.10, 0, 1)
    movsd .Lc_085(%rip), %xmm12
    subsd %xmm8, %xmm12      # xmm12 = 0.85 - b
    movsd .Lc_010(%rip), %xmm13
    divsd %xmm13, %xmm12     # xmm12 = (0.85-b)/0.10

    # Clamp to [0, 1]
    comisd .Lc_0(%rip), %xmm12
    jge   .Lclamp_low_done
    movsd .Lc_0(%rip), %xmm12
.Lclamp_low_done:
    comisd .Lc_1(%rip), %xmm12
    jle   .Lclamp_high_done
    movsd .Lc_1(%rip), %xmm12
.Lclamp_high_done:
    # xmm12 = a

    # b2 = min((0.75 - z) / 0.50, 1)
    movsd .Lc_075(%rip), %xmm13
    subsd %xmm11, %xmm13     # xmm13 = 0.75 - z
    movsd .Lc_050(%rip), %xmm14
    divsd %xmm14, %xmm13     # xmm13 = (0.75-z)/0.50

    # Cap at 1
    comisd .Lc_1(%rip), %xmm13
    jle   .Lb2_done
    movsd .Lc_1(%rip), %xmm13
.Lb2_done:
    # xmm13 = b2

    # result = max(a, b2)
    maxsd %xmm13, %xmm12     # xmm12 = max(a, b2)

    # Final cap at 1
    comisd .Lc_1(%rip), %xmm12
    jle   .Lresult_capped
    movsd .Lc_1(%rip), %xmm12
.Lresult_capped:
    # xmm12 = result

.Lstore_result:
    # Store to flat[i]
    movq  %rcx, %rax
    imulq $8, %rax
    addq  %r14, %rax
    movsd %xmm12, (%rax)

    incq  %rcx
    jmp   .Lloop

.Ldone:
    popq  %r14
    popq  %r13
    popq  %r12
    ret

.section .note.GNU-stack,"",@progbits
